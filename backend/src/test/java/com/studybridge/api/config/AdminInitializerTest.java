package com.studybridge.api.config;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.studybridge.api.entity.User;
import com.studybridge.api.repository.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.util.ReflectionTestUtils;

/**
 * 관리자 초기화: 비밀번호는 코드가 아니라 ADMIN_INITIAL_PASSWORD 로만 받는다.
 * 운영 DB 처럼 관리자가 이미 있으면 아무것도 하지 않고, 새 설치에서 값이 없거나 너무 짧으면 계정을 만들지 않는다.
 */
class AdminInitializerTest {

    private UserRepository userRepository;
    private PasswordEncoder passwordEncoder;
    private AdminInitializer initializer;

    @BeforeEach
    void setUp() {
        userRepository = mock(UserRepository.class);
        passwordEncoder = mock(PasswordEncoder.class);
        when(passwordEncoder.encode(any())).thenAnswer(inv -> "{enc}" + inv.getArgument(0));
        initializer = new AdminInitializer(userRepository, passwordEncoder);
    }

    private void givenPassword(String value) {
        ReflectionTestUtils.setField(initializer, "initialPassword", value);
    }

    @Test
    void existingAdminIsLeftUntouchedEvenWithoutPassword() throws Exception {
        when(userRepository.existsByEmail("admin@studybridge.com")).thenReturn(true);
        givenPassword("");

        initializer.run();

        verify(userRepository, never()).save(any());
        verify(passwordEncoder, never()).encode(any());
    }

    @Test
    void newInstallWithoutPasswordDoesNotCreateAdmin() throws Exception {
        when(userRepository.existsByEmail("admin@studybridge.com")).thenReturn(false);
        givenPassword("");

        initializer.run();

        verify(userRepository, never()).save(any());
    }

    @Test
    void newInstallWithTooShortPasswordDoesNotCreateAdmin() throws Exception {
        when(userRepository.existsByEmail("admin@studybridge.com")).thenReturn(false);
        givenPassword("short");

        initializer.run();

        verify(userRepository, never()).save(any());
    }

    @Test
    void newInstallWithPasswordCreatesAdminFromEnvironmentValue() throws Exception {
        when(userRepository.existsByEmail("admin@studybridge.com")).thenReturn(false);
        givenPassword("a-strong-initial-pass");

        initializer.run();

        ArgumentCaptor<User> saved = ArgumentCaptor.forClass(User.class);
        verify(userRepository).save(saved.capture());
        verify(passwordEncoder).encode("a-strong-initial-pass");
        org.junit.jupiter.api.Assertions.assertEquals("admin@studybridge.com", saved.getValue().getEmail());
        org.junit.jupiter.api.Assertions.assertEquals("ADMIN", saved.getValue().getRole());
        org.junit.jupiter.api.Assertions.assertEquals("{enc}a-strong-initial-pass", saved.getValue().getPassword());
    }
}
