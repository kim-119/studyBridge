package com.studybridge.api.config;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.net.URI;
import java.net.URL;
import java.time.Duration;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;
import software.amazon.awssdk.services.s3.presigner.model.GetObjectPresignRequest;

/**
 * S3 호환 스토리지(MinIO) 전환 계약.
 *  - 새 설정(endpoint / public-endpoint / path-style-access)이 비어 있으면 운영 AWS S3 동작과 같다.
 *  - endpoint 가 있으면 서버 내부 호출(S3Client)은 그 주소로, presigned URL 은 클라이언트가 접근 가능한 public-endpoint 로 서명한다.
 *  - 내부 서비스명(minio)이 클라이언트에 돌려주는 URL 에 섞이지 않는다.
 */
class S3ConfigTest {

    private static final String BUCKET = "studybridge-materials";
    // AWS 문서의 공식 예시 자격증명(실제 키 아님) — presign 은 네트워크 없이 서명만 계산한다.
    private static final String DUMMY_ACCESS = "AKIAIOSFODNN7EXAMPLE";
    private static final String DUMMY_SECRET = "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY";

    private HttpServer stub;

    @AfterEach
    void stopStub() {
        if (stub != null) {
            stub.stop(0);
        }
    }

    private static S3Config config(String endpoint, String publicEndpoint, boolean pathStyle) {
        S3Config config = new S3Config();
        ReflectionTestUtils.setField(config, "accessKey", DUMMY_ACCESS);
        ReflectionTestUtils.setField(config, "secretKey", DUMMY_SECRET);
        ReflectionTestUtils.setField(config, "region", "ap-northeast-2");
        ReflectionTestUtils.setField(config, "endpoint", endpoint);
        ReflectionTestUtils.setField(config, "publicEndpoint", publicEndpoint);
        ReflectionTestUtils.setField(config, "pathStyleAccess", pathStyle);
        return config;
    }

    /** aws-chunked: "<hex-size>;chunk-signature=...\r\n<data>\r\n" 반복, 크기 0 청크로 끝. */
    private static byte[] decodeAwsChunked(byte[] raw) {
        java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
        int pos = 0;
        while (pos < raw.length) {
            int lineEnd = pos;
            while (lineEnd + 1 < raw.length && !(raw[lineEnd] == '\r' && raw[lineEnd + 1] == '\n')) {
                lineEnd++;
            }
            String header = new String(raw, pos, lineEnd - pos, java.nio.charset.StandardCharsets.US_ASCII);
            int size = Integer.parseInt(header.split(";")[0].trim(), 16);
            pos = lineEnd + 2;
            if (size == 0) {
                break;
            }
            out.write(raw, pos, size);
            pos += size + 2;
        }
        return out.toByteArray();
    }

    private static URL presign(S3Presigner presigner, String key) {
        return presigner.presignGetObject(GetObjectPresignRequest.builder()
                .signatureDuration(Duration.ofHours(1))
                .getObjectRequest(b -> b.bucket(BUCKET).key(key))
                .build()).url();
    }

    @Test
    void defaultsKeepProductionAwsBehaviour() {
        S3Config config = config("", "", false);

        try (S3Client client = config.s3Client(); S3Presigner presigner = config.s3Presigner()) {
            assertTrue(client.serviceClientConfiguration().endpointOverride().isEmpty(),
                    "endpoint 미설정이면 AWS 기본 엔드포인트를 써야 한다");
            URL url = presign(presigner, "materials/a.pdf");
            assertEquals("https", url.getProtocol());
            assertEquals(BUCKET + ".s3.ap-northeast-2.amazonaws.com", url.getHost(),
                    "운영 presigned URL 은 기존과 같은 virtual-hosted 형식이어야 한다");
        }
    }

    @Test
    void clientUsesInternalEndpointWithPathStyle() throws Exception {
        AtomicReference<String> seenPath = new AtomicReference<>();
        AtomicReference<String> seenHost = new AtomicReference<>();
        stub = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        stub.createContext("/", exchange -> {
            seenPath.set(exchange.getRequestURI().getPath());
            seenHost.set(exchange.getRequestHeaders().getFirst("Host"));
            byte[] body = exchange.getRequestBody().readAllBytes();
            String sha = exchange.getRequestHeaders().getFirst("x-amz-content-sha256");
            if (sha != null && sha.startsWith("STREAMING-")) {
                body = decodeAwsChunked(body); // http 엔드포인트에는 서명 청크(aws-chunked)로 보낸다 — S3/MinIO 처럼 풀어서 본문을 얻는다
            }
            // SDK 는 PUT 응답 ETag 를 객체 본문 MD5 와 대조한다 → 스텁도 실제 S3 처럼 객체 본문의 MD5 를 돌려준다.
            String md5;
            try {
                md5 = java.util.HexFormat.of().formatHex(java.security.MessageDigest.getInstance("MD5").digest(body));
            } catch (java.security.NoSuchAlgorithmException e) {
                throw new IllegalStateException(e);
            }
            exchange.getResponseHeaders().add("ETag", "\"" + md5 + "\"");
            exchange.sendResponseHeaders(200, -1);
            exchange.close();
        });
        stub.start();
        String internal = "http://127.0.0.1:" + stub.getAddress().getPort();

        S3Config config = config(internal, "https://files.example.test:8443", true);
        try (S3Client client = config.s3Client()) {
            assertEquals(URI.create(internal), client.serviceClientConfiguration().endpointOverride().orElseThrow());
            client.putObject(PutObjectRequest.builder().bucket(BUCKET).key("materials/1/a.pdf").build(),
                    RequestBody.fromString("pdf"));
        }

        assertEquals("/" + BUCKET + "/materials/1/a.pdf", seenPath.get(), "MinIO 는 path-style 요청이어야 한다");
        assertEquals("127.0.0.1:" + stub.getAddress().getPort(), seenHost.get(),
                "서버 내부 호출은 public-endpoint 가 아니라 내부 endpoint 로 가야 한다");
    }

    @Test
    void presignerSignsForClientReachablePublicEndpoint() {
        S3Config config = config("http://minio:9000", "https://192.168.0.10:8443", true);

        try (S3Presigner presigner = config.s3Presigner()) {
            URL url = presign(presigner, "materials/7/note.pdf");
            assertEquals("https://192.168.0.10:8443/" + BUCKET + "/materials/7/note.pdf", url.toString().split("\\?")[0]);
            assertTrue(url.getQuery().contains("X-Amz-SignedHeaders=host"), "Host 를 서명에 포함해야 한다(프록시는 Host 를 보존)");
            assertFalse(url.toString().contains("minio"), "내부 서비스명은 클라이언트 URL 에 노출되지 않아야 한다");
        }
    }

    @Test
    void presignerFallsBackToEndpointWhenPublicEndpointIsBlank() {
        S3Config config = config("http://127.0.0.1:9000", " ", true);

        try (S3Presigner presigner = config.s3Presigner()) {
            URL url = presign(presigner, "k.pdf");
            assertEquals("http://127.0.0.1:9000/" + BUCKET + "/k.pdf", url.toString().split("\\?")[0]);
        }
    }

    @Test
    void malformedEndpointFailsFastWithEnvName() {
        S3Config config = config("minio:9000", "", true);

        IllegalStateException e = assertThrows(IllegalStateException.class, config::s3Client);
        assertTrue(e.getMessage().contains("AWS_S3_ENDPOINT"), e.getMessage());

        S3Config badPublic = config("http://minio:9000", "192.168.0.10:8443", true);
        IllegalStateException e2 = assertThrows(IllegalStateException.class, badPublic::s3Presigner);
        assertTrue(e2.getMessage().contains("AWS_S3_PUBLIC_ENDPOINT"), e2.getMessage());
    }
}
