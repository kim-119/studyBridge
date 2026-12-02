package com.studybridge.api.config;

import com.studybridge.api.entity.User;
import com.studybridge.api.repository.UserRepository;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

import java.util.Optional;

/**
 * 관리자 계정 초기화 — 비밀번호는 코드·로그에 두지 않는다.
 *  - 관리자 계정이 없고 ADMIN_INITIAL_PASSWORD(12자 이상)가 있으면 그 값으로 1회 생성한다. 없으면 생성하지 않고 안내만 남긴다.
 *  - 이미 있는 관리자는 바꾸지 않는다. 단, 과거 공개 저장소에 노출됐던 기본 비밀번호를 그대로 쓰고 있으면 경고하고,
 *    ADMIN_ROTATE_DEFAULT_PASSWORD=true + ADMIN_INITIAL_PASSWORD 가 있으면 그 값으로 교체한다(설정 방법은 README "실행 및 설치 필수 조건").
 */
@Slf4j
@Component
public class AdminInitializer implements CommandLineRunner {

    /** 과거 버전이 하드코딩·로그 출력했던 기본 비밀번호(공개됨). 자격 증명이 아니라 "사용 금지 값" 검사용이다. */
    private static final String LEAKED_DEFAULT_PASSWORD = "admin1234";
    static final int MIN_PASSWORD_LENGTH = 12;

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final String adminEmail;
    private final String initialPassword;
    private final boolean rotateLeakedDefault;

    @Autowired
    public AdminInitializer(UserRepository userRepository,
                            PasswordEncoder passwordEncoder,
                            @Value("${app.admin.email:admin@studybridge.com}") String adminEmail,
                            @Value("${app.admin.initial-password:}") String initialPassword,
                            @Value("${app.admin.rotate-default-password:false}") boolean rotateLeakedDefault) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.adminEmail = adminEmail;
        this.initialPassword = initialPassword == null ? "" : initialPassword;
        this.rotateLeakedDefault = rotateLeakedDefault;
    }

    @Override
    public void run(String... args) {
        Optional<User> existing = userRepository.findByEmail(adminEmail);
        if (existing.isEmpty()) {
            createIfConfigured();
            return;
        }
        User admin = existing.get();
        if (admin.getPassword() != null && passwordEncoder.matches(LEAKED_DEFAULT_PASSWORD, admin.getPassword())) {
            if (rotateLeakedDefault && isStrong(initialPassword)) {
                admin.setPassword(passwordEncoder.encode(initialPassword));
                userRepository.save(admin);
                log.warn("[어드민 초기화] 관리자({})의 공개된 이전 기본 비밀번호를 ADMIN_INITIAL_PASSWORD 값으로 교체했습니다.", adminEmail);
            } else {
                log.warn("[어드민 초기화] 관리자({})가 공개된 이전 기본 비밀번호를 사용 중입니다 — 즉시 교체하세요"
                        + "(로그인 후 비밀번호 변경, 또는 ADMIN_INITIAL_PASSWORD + ADMIN_ROTATE_DEFAULT_PASSWORD=true 로 재기동).", adminEmail);
            }
        } else {
            log.info("[어드민 초기화] 관리자 계정이 이미 존재합니다.");
        }
    }

    private void createIfConfigured() {
        if (initialPassword.isBlank()) {
            log.warn("[어드민 초기화] 관리자 계정({})이 없습니다. 만들려면 ADMIN_INITIAL_PASSWORD({}자 이상)를 설정하고 재기동하세요.",
                    adminEmail, MIN_PASSWORD_LENGTH);
            return;
        }
        if (!isStrong(initialPassword)) {
            log.warn("[어드민 초기화] ADMIN_INITIAL_PASSWORD 가 {}자 미만이라 관리자 계정을 만들지 않았습니다.", MIN_PASSWORD_LENGTH);
            return;
        }
        User admin = User.builder()
                .email(adminEmail)
                .password(passwordEncoder.encode(initialPassword))
                .displayName("시스템 관리자")
                .major("SYSTEM")
                .status("ACTIVE")
                .role("ADMIN")
                .isSubscribed(true)
                .build();
        userRepository.save(admin);
        // 비밀번호는 로그에 남기지 않는다.
        log.info("[어드민 초기화] 관리자 계정({})을 ADMIN_INITIAL_PASSWORD 로 생성했습니다. 첫 로그인 후 비밀번호를 변경하세요.", adminEmail);
    }

    private static boolean isStrong(String password) {
        return password != null && password.length() >= MIN_PASSWORD_LENGTH;
    }
}
