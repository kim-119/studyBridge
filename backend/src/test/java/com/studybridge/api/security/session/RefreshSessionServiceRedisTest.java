package com.studybridge.api.security.session;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.util.Map;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.data.redis.connection.lettuce.LettuceConnectionFactory;
import org.springframework.data.redis.core.StringRedisTemplate;

/**
 * 기기(세션)별 refresh 토큰 저장소(실제 Redis 필요 — 일회용 Redis 로만: SB_TEST_REDIS_PORT). 없으면 건너뛴다.
 * 웹과 Android 가 같은 계정으로 동시에 로그인해도 서로의 refresh 토큰을 무효화하지 않는다.
 */
@EnabledIfEnvironmentVariable(named = "SB_TEST_REDIS_PORT", matches = "\\d+")
class RefreshSessionServiceRedisTest {

    private static final long U = 910_001L;
    private static final long WEEK = 7L * 24 * 3600_000L;

    static final class MutableClock extends Clock {
        Instant now = Instant.parse("2026-12-01T00:00:00Z");
        void advance(Duration d) { now = now.plus(d); }
        @Override public ZoneId getZone() { return ZoneId.of("Asia/Seoul"); }
        @Override public Clock withZone(ZoneId zone) { return this; }
        @Override public Instant instant() { return now; }
    }

    private LettuceConnectionFactory factory;
    private StringRedisTemplate redis;
    private MutableClock clock;
    private RefreshSessionService sessions;

    @BeforeEach
    void setUp() {
        factory = new LettuceConnectionFactory("127.0.0.1", Integer.parseInt(System.getenv("SB_TEST_REDIS_PORT")));
        factory.afterPropertiesSet();
        redis = new StringRedisTemplate(factory);
        redis.afterPropertiesSet();
        clock = new MutableClock();
        sessions = new RefreshSessionService(redis, clock, 10);
        redis.delete(RefreshSessionService.KEY_PREFIX + U);
    }

    @AfterEach
    void tearDown() {
        redis.delete(RefreshSessionService.KEY_PREFIX + U);
        factory.destroy();
    }

    private long exp() { return clock.millis() + WEEK; }

    @Test
    void webAndAndroidSessionsRotateIndependently() {
        String web = sessions.newSessionId();
        String app = sessions.newSessionId();
        assertNotEquals(web, app);
        sessions.admit(U, web, "web-r1", exp());
        sessions.admit(U, app, "app-r1", exp());   // 두 번째 기기 로그인이 첫 기기를 무효화하지 않는다
        assertTrue(sessions.rotate(U, web, "web-r1", "web-r2", exp()));
        assertTrue(sessions.rotate(U, app, "app-r1", "app-r2", exp()));
        assertEquals(2, sessions.activeSessionCount(U));
    }

    @Test
    void rotatedOrForeignTokenIsRejected() {
        String web = sessions.newSessionId();
        sessions.admit(U, web, "web-r1", exp());
        assertTrue(sessions.rotate(U, web, "web-r1", "web-r2", exp()));
        assertFalse(sessions.rotate(U, web, "web-r1", "web-r3", exp()), "이미 교체된 refresh 재사용 거부");
        assertFalse(sessions.rotate(U, "unknown", "web-r2", "x", exp()), "없는 세션 거부");
        assertTrue(sessions.rotate(U, web, "web-r2", "web-r3", exp()), "정상 토큰은 계속 동작");
    }

    @Test
    void logoutRevokesOnlyThisDeviceAndPasswordChangeRevokesAll() {
        String web = sessions.newSessionId();
        String app = sessions.newSessionId();
        sessions.admit(U, web, "web-r1", exp());
        sessions.admit(U, app, "app-r1", exp());
        sessions.revoke(U, web);
        assertFalse(sessions.rotate(U, web, "web-r1", "web-r2", exp()), "로그아웃한 웹 세션");
        assertTrue(sessions.rotate(U, app, "app-r1", "app-r2", exp()), "앱 세션은 유지");
        sessions.revokeAll(U);
        assertFalse(sessions.rotate(U, app, "app-r2", "app-r3", exp()));
        assertEquals(0, sessions.activeSessionCount(U));
    }

    @Test
    void expiredSessionIsRejected() {
        String web = sessions.newSessionId();
        sessions.admit(U, web, "web-r1", clock.millis() + 60_000);
        clock.advance(Duration.ofMinutes(2));
        assertFalse(sessions.rotate(U, web, "web-r1", "web-r2", exp()));
    }

    @Test
    void sessionCountIsCappedEvictingSoonestToExpire() {
        String first = sessions.newSessionId();
        sessions.admit(U, first, "r-first", clock.millis() + 1_000);  // 가장 먼저 만료
        for (int i = 0; i < 10; i++) {
            sessions.admit(U, sessions.newSessionId(), "r-" + i, exp());
        }
        assertEquals(10, sessions.activeSessionCount(U));
        assertFalse(sessions.rotate(U, first, "r-first", "x", exp()), "상한 초과 시 가장 먼저 만료될 세션을 정리");
    }

    @Test
    void rawRefreshTokenIsNeverStored() {
        String web = sessions.newSessionId();
        sessions.admit(U, web, "very-secret-refresh-token", exp());
        Map<Object, Object> stored = redis.opsForHash().entries(RefreshSessionService.KEY_PREFIX + U);
        assertFalse(stored.toString().contains("very-secret-refresh-token"), "토큰 원문 대신 SHA-256 만 저장");
        assertTrue(redis.getExpire(RefreshSessionService.KEY_PREFIX + U) > 0, "키에 TTL");
    }
}
