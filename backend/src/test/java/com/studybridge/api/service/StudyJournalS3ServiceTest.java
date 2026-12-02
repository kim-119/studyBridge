package com.studybridge.api.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;

import java.nio.charset.StandardCharsets;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;
import software.amazon.awssdk.services.s3.model.ServerSideEncryption;

/**
 * 학습일지 SSE 모드 계약.
 *  - 기본(S3) / KMS 동작은 운영과 같다(회귀 방지).
 *  - NONE: SSE 헤더를 보내지 않는다 — KMS 가 없는 S3 호환 스토리지(MinIO 기본 구성)는 SSE 헤더가 붙은 PUT 을 거부한다.
 */
class StudyJournalS3ServiceTest {

    private static PutObjectRequest putWith(String sseMode, String kmsKeyId) {
        S3Client s3 = mock(S3Client.class);
        StudyJournalS3Service service = new StudyJournalS3Service(
                s3, "", "studybridge-materials", "study-journals", sseMode, kmsKeyId);

        service.putJournalJson("study-journals/user-1/material-2/k.json",
                "{}".getBytes(StandardCharsets.UTF_8), Map.of("userId", "1"));

        ArgumentCaptor<PutObjectRequest> captor = ArgumentCaptor.forClass(PutObjectRequest.class);
        verify(s3).putObject(captor.capture(), any(RequestBody.class));
        return captor.getValue();
    }

    @Test
    void defaultModeKeepsSseS3() {
        assertEquals(ServerSideEncryption.AES256, putWith("S3", "").serverSideEncryption());
        assertEquals(ServerSideEncryption.AES256, putWith("", "").serverSideEncryption());
    }

    @Test
    void kmsModeKeepsSseKms() {
        assertEquals(ServerSideEncryption.AWS_KMS, putWith("KMS", "").serverSideEncryption());
        PutObjectRequest withKey = putWith("S3", "arn:aws:kms:ap-northeast-2:111122223333:key/example");
        assertEquals(ServerSideEncryption.AWS_KMS, withKey.serverSideEncryption());
        assertEquals("arn:aws:kms:ap-northeast-2:111122223333:key/example", withKey.ssekmsKeyId());
    }

    @Test
    void noneModeSendsNoEncryptionHeader() {
        PutObjectRequest req = putWith("NONE", "");
        assertNull(req.serverSideEncryption(), "NONE 모드는 SSE 헤더를 보내지 않아야 한다");
        assertNull(req.ssekmsKeyId());
        assertEquals("studybridge-materials", req.bucket());
        assertEquals("application/json", req.contentType());

        assertNull(putWith("none", "").serverSideEncryption(), "대소문자 무시");
    }
}
