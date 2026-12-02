package com.studybridge.api.config;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.studybridge.api.entity.User;
import com.studybridge.api.repository.UserRepository;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;

/**
 * 관리자 초기화: 하드코딩 비밀번호 없음, 비밀번호를 로그에 남기지 않음, 환경변수로만 최초 생성.
 * 공개 저장소에 노출됐던 이전 기본 비밀번호를 쓰는 기존 관리자는 경고(선택 시 교체)한다.
 */
@ExtendWith(OutputCaptureExtension.class)
class AdminInitializerTest {

    private static final String EMAIL = "admin@studybridge.com";
    private static final String STRONG = "S3cure-Admin-Initial-2027!";
    private final PasswordEncoder encoder = new BCryptPasswordEncoder(4);

    private AdminInitializer init(UserRepository repo, String password, boolean rotate) {
        return new AdminInitializer(repo, encoder, EMAIL, password, rotate);
    }

    @Test
    void withoutInitialPasswordNoAdminIsCreatedAndNothingSecretIsLogged(CapturedOutput out) throws Exception {
        UserRepository repo = mock(UserRepository.class);
        when(repo.findByEmail(EMAIL)).thenReturn(Optional.empty());
        init(repo, "", false).run();
        verify(repo, never()).save(any());
        assertTrue(out.getAll().contains("ADMIN_INITIAL_PASSWORD"), "설정 안내");
        assertFalse(out.getAll().contains("admin1234"));
    }

    @Test
    void createsAdminFromEnvironmentWithoutLoggingThePassword(CapturedOutput out) throws Exception {
        UserRepository repo = mock(UserRepository.class);
        when(repo.findByEmail(EMAIL)).thenReturn(Optional.empty());
        init(repo, STRONG, false).run();
        ArgumentCaptor<User> saved = ArgumentCaptor.forClass(User.class);
        verify(repo).save(saved.capture());
        assertEquals("ADMIN", saved.getValue().getRole());
        assertTrue(encoder.matches(STRONG, saved.getValue().getPassword()));
        assertFalse(out.getAll().contains(STRONG), "비밀번호 로그 출력 금지");
    }

    @Test
    void weakInitialPasswordIsRefused() throws Exception {
        UserRepository repo = mock(UserRepository.class);
        when(repo.findByEmail(EMAIL)).thenReturn(Optional.empty());
        init(repo, "short1", false).run();
        verify(repo, never()).save(any());
    }

    @Test
    void existingAdminWithLeakedDefaultIsWarnedAndOptionallyRotated(CapturedOutput out) throws Exception {
        User admin = User.builder().email(EMAIL).role("ADMIN").password(encoder.encode("admin1234")).build();
        UserRepository repo = mock(UserRepository.class);
        when(repo.findByEmail(EMAIL)).thenReturn(Optional.of(admin));

        init(repo, "", false).run();
        verify(repo, never()).save(any());
        assertTrue(out.getAll().contains("공개된 이전 기본 비밀번호"), "교체 경고");

        init(repo, STRONG, true).run();
        verify(repo).save(admin);
        assertTrue(encoder.matches(STRONG, admin.getPassword()), "선택 시 교체");
        assertFalse(out.getAll().contains(STRONG));
    }

    @Test
    void existingAdminWithCustomPasswordIsLeftAlone() throws Exception {
        User admin = User.builder().email(EMAIL).role("ADMIN").password(encoder.encode("custom-password-xyz")).build();
        UserRepository repo = mock(UserRepository.class);
        when(repo.findByEmail(EMAIL)).thenReturn(Optional.of(admin));
        init(repo, STRONG, true).run();
        verify(repo, never()).save(any());
    }
}
