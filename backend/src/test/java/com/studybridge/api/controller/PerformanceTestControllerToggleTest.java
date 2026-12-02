package com.studybridge.api.controller;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;

import com.studybridge.api.repository.AgentChatRoomRepository;
import com.studybridge.api.repository.ChatMessageRepository;
import com.studybridge.api.repository.UserRepository;
import com.studybridge.api.service.RedisChatService;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.data.redis.core.RedisTemplate;

/** /api/test/** (성능 시드 등)는 기본 비활성. 개발·테스트 환경에서만 APP_TEST_ENDPOINTS_ENABLED=true 로 켠다. */
class PerformanceTestControllerToggleTest {

    @SuppressWarnings("unchecked")
    private final ApplicationContextRunner runner = new ApplicationContextRunner()
            .withBean(RedisChatService.class, () -> mock(RedisChatService.class))
            .withBean(ChatMessageRepository.class, () -> mock(ChatMessageRepository.class))
            .withBean(UserRepository.class, () -> mock(UserRepository.class))
            .withBean(AgentChatRoomRepository.class, () -> mock(AgentChatRoomRepository.class))
            .withBean(RedisTemplate.class, () -> mock(RedisTemplate.class))
            .withUserConfiguration(PerformanceTestController.class);

    @Test
    void disabledByDefault() {
        runner.run(ctx -> assertThat(ctx).doesNotHaveBean(PerformanceTestController.class));
    }

    @Test
    void enabledOnlyWhenExplicitlyRequested() {
        runner.withPropertyValues("app.test-endpoints.enabled=true")
                .run(ctx -> assertThat(ctx).hasSingleBean(PerformanceTestController.class));
    }
}
