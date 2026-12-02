package com.studybridge.api.config;

import com.studybridge.api.entity.User;
import com.studybridge.api.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

@Slf4j
@Component
@RequiredArgsConstructor
public class AdminInitializer implements CommandLineRunner {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;

    /** 최초 관리자 비밀번호. 코드에 두지 않고 환경변수(운영: 서버 비밀 파일 spring.env)로만 받는다. */
    @Value("${ADMIN_INITIAL_PASSWORD:}")
    private String initialPassword;

    private static final int MIN_INITIAL_PASSWORD_LENGTH = 8;

    @Override
    public void run(String... args) throws Exception {
        String adminEmail = "admin@studybridge.com";

        // 시스템 기동 시 어드민 계정 존재 여부 검사
        if (!userRepository.existsByEmail(adminEmail)) {
            if (initialPassword == null || initialPassword.isBlank()
                    || initialPassword.length() < MIN_INITIAL_PASSWORD_LENGTH) {
                log.error("[어드민 초기화] 관리자 계정이 없지만 ADMIN_INITIAL_PASSWORD 가 비어 있거나 {}자 미만이라 생성하지 않습니다. "
                        + "환경변수(또는 spring.env)에 ADMIN_INITIAL_PASSWORD 를 설정하고 다시 시작하세요.", MIN_INITIAL_PASSWORD_LENGTH);
                return;
            }
            log.info("[어드민 초기화] 시스템 내 관리자 계정이 존재하지 않아 ADMIN_INITIAL_PASSWORD 로 초기 생성합니다.");

            User admin = User.builder()
                    .email(adminEmail)
                    .password(passwordEncoder.encode(initialPassword))
                    .displayName("시스템 관리자")
                    .major("SYSTEM")
                    .status("ACTIVE")
                    .role("ADMIN")
                    .isSubscribed(true) // 관리자는 구독 상태 활성화
                    .build();

            userRepository.save(admin);
            log.info("[어드민 초기화 완료] 이메일: {}", adminEmail);
        } else {
            log.info("[어드민 초기화] 관리자 계정이 이미 데이터베이스에 존재합니다.");
        }
    }
}
