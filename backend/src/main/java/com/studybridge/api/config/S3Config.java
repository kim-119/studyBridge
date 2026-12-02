package com.studybridge.api.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.S3ClientBuilder;
import software.amazon.awssdk.services.s3.S3Configuration;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;

import java.net.URI;

/**
 * S3 클라이언트 설정.
 *
 * 운영(AWS S3): endpoint / public-endpoint / path-style-access 를 비워 두면 기존과 완전히 같다(AWS 기본 엔드포인트, virtual-hosted URL).
 * S3 호환 스토리지(Portable MinIO): 환경변수만으로 전환한다.
 *  - AWS_S3_ENDPOINT          서버 내부 호출(S3Client) 주소. 예) http://minio:9000 (Docker 내부망)
 *  - AWS_S3_PUBLIC_ENDPOINT   presigned URL 을 서명할 "클라이언트가 접근 가능한" 주소. 예) https://192.168.0.10:8443
 *                              SigV4 는 Host 를 서명하므로 URL 은 서명 후 바꾸지 않는다. 앞단 프록시는 Host 를 그대로 MinIO 에 전달해야 한다.
 *                              비우면 AWS_S3_ENDPOINT 로 서명한다(내부 주소가 클라이언트에 노출되므로 Portable 에서는 반드시 지정).
 *  - AWS_S3_PATH_STYLE_ACCESS  true = https://host/bucket/key (MinIO). 기본 false.
 */
@Configuration
public class S3Config {

    @Value("${cloud.aws.credentials.access-key:}")
    private String accessKey;

    @Value("${cloud.aws.credentials.secret-key:}")
    private String secretKey;

    @Value("${cloud.aws.region.static:eu-west-3}")
    private String region;

    @Value("${cloud.aws.s3.endpoint:}")
    private String endpoint;

    @Value("${cloud.aws.s3.public-endpoint:}")
    private String publicEndpoint;

    @Value("${cloud.aws.s3.path-style-access:false}")
    private boolean pathStyleAccess;

    @Bean
    public S3Client s3Client() {
        S3ClientBuilder builder = S3Client.builder().region(Region.of(region));
        if (!accessKey.isEmpty() && !secretKey.isEmpty()) {
            builder.credentialsProvider(StaticCredentialsProvider.create(
                    AwsBasicCredentials.create(accessKey, secretKey)
            ));
        }
        URI internal = toEndpointUri(endpoint, "AWS_S3_ENDPOINT");
        if (internal != null) {
            builder.endpointOverride(internal);
        }
        if (pathStyleAccess) {
            builder.serviceConfiguration(pathStyleConfiguration());
        }
        return builder.build();
    }

    @Bean
    public S3Presigner s3Presigner() {
        S3Presigner.Builder builder = S3Presigner.builder().region(Region.of(region));
        if (!accessKey.isEmpty() && !secretKey.isEmpty()) {
            builder.credentialsProvider(StaticCredentialsProvider.create(
                    AwsBasicCredentials.create(accessKey, secretKey)
            ));
        }
        URI signing = toEndpointUri(publicEndpoint, "AWS_S3_PUBLIC_ENDPOINT");
        if (signing == null) {
            signing = toEndpointUri(endpoint, "AWS_S3_ENDPOINT");
        }
        if (signing != null) {
            builder.endpointOverride(signing);
        }
        if (pathStyleAccess) {
            builder.serviceConfiguration(pathStyleConfiguration());
        }
        return builder.build();
    }

    private static S3Configuration pathStyleConfiguration() {
        return S3Configuration.builder().pathStyleAccessEnabled(true).build();
    }

    /** 빈 값이면 null(=AWS 기본). 값이 있으면 http(s)://host[:port] 형태만 허용하고 잘못된 값은 기동 시 바로 실패시킨다. */
    private static URI toEndpointUri(String value, String envName) {
        if (value == null || value.isBlank()) {
            return null;
        }
        String trimmed = value.trim().replaceAll("/+$", "");
        URI uri;
        try {
            uri = URI.create(trimmed);
        } catch (IllegalArgumentException e) {
            throw new IllegalStateException(envName + " 값이 URL 형식이 아닙니다: " + trimmed, e);
        }
        String scheme = uri.getScheme();
        if (!("http".equalsIgnoreCase(scheme) || "https".equalsIgnoreCase(scheme)) || uri.getHost() == null) {
            throw new IllegalStateException(envName + " 는 http(s)://호스트[:포트] 형식이어야 합니다: " + trimmed);
        }
        return uri;
    }
}
