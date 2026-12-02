package com.studybridge.api.security.session;

import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.stereotype.Service;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Clock;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * 일반 계정의 기기(세션)별 refresh 토큰 저장소 — Redis Hash(키 = 사용자, 필드 = 기기 세션 id).
 *
 * 기존 refresh_tokens 테이블은 email UNIQUE(계정당 1행)라 웹과 Android 를 동시에 쓰면 나중 로그인이 앞 기기의 토큰을 덮었다.
 * 스키마를 바꾸지 않고, 체험 계정 기기 슬롯(ExhibitSessionService)과 같은 Redis 패턴으로 기기마다 세션을 둔다.
 *  - 값 = SHA-256(refresh 토큰):만료시각(ms). 토큰 원문은 저장하지 않는다.
 *  - 회전(rotate)은 Lua 로 원자적: 저장된 해시와 제시된 토큰이 같을 때만 새 토큰으로 바꾼다(이미 교체된 토큰 재사용 거부).
 *  - 로그아웃 = 이 기기 세션만 삭제, 비밀번호 변경 = 계정의 모든 세션 삭제.
 *  - 사용자당 세션 상한(기본 10) — 넘으면 가장 먼저 만료될 세션부터 정리.
 * Redis 는 RDB 스냅샷으로 영속(compose redis). 정상 종료 시 저장되며, 비정상 종료 시 마지막 스냅샷 이후 세션은 재로그인 필요.
 */
@Slf4j
@Service
public class RefreshSessionService {

    public static final String KEY_PREFIX = "studybridge:auth:refresh:u";

    /** KEYS[1]=hash, ARGV: now, sid, value(hash:exp), exp, max */
    private static final DefaultRedisScript<Long> ADMIT = new DefaultRedisScript<>("""
            local now = tonumber(ARGV[1])
            local all = redis.call('HGETALL', KEYS[1])
            for i = 1, #all, 2 do
              local exp = tonumber(string.match(all[i + 1], ':(%d+)$') or '0')
              if exp <= now then redis.call('HDEL', KEYS[1], all[i]) end
            end
            redis.call('HSET', KEYS[1], ARGV[2], ARGV[3])
            local max = tonumber(ARGV[5])
            while redis.call('HLEN', KEYS[1]) > max do
              local rest = redis.call('HGETALL', KEYS[1])
              local victim, best = nil, nil
              for i = 1, #rest, 2 do
                if rest[i] ~= ARGV[2] then
                  local exp = tonumber(string.match(rest[i + 1], ':(%d+)$') or '0')
                  if best == nil or exp < best then best = exp; victim = rest[i] end
                end
              end
              if victim == nil then break end
              redis.call('HDEL', KEYS[1], victim)
            end
            local ttl = tonumber(ARGV[4]) - now
            if ttl > 0 and redis.call('PTTL', KEYS[1]) < ttl then redis.call('PEXPIRE', KEYS[1], ttl) end
            return redis.call('HLEN', KEYS[1])
            """, Long.class);

    /** KEYS[1]=hash, ARGV: now, sid, oldHash, newValue(hash:exp), newExp */
    private static final DefaultRedisScript<Long> ROTATE = new DefaultRedisScript<>("""
            local v = redis.call('HGET', KEYS[1], ARGV[2])
            if not v then return 0 end
            local h, exp = string.match(v, '^([^:]+):(%d+)$')
            if not h or tonumber(exp) <= tonumber(ARGV[1]) then
              redis.call('HDEL', KEYS[1], ARGV[2])
              return 0
            end
            if h ~= ARGV[3] then return 0 end
            redis.call('HSET', KEYS[1], ARGV[2], ARGV[4])
            local ttl = tonumber(ARGV[5]) - tonumber(ARGV[1])
            if ttl > 0 and redis.call('PTTL', KEYS[1]) < ttl then redis.call('PEXPIRE', KEYS[1], ttl) end
            return 1
            """, Long.class);

    private final StringRedisTemplate redis;
    private final Clock clock;
    private final int maxSessionsPerUser;

    @Autowired
    public RefreshSessionService(StringRedisTemplate redis, Clock clock,
                                 @Value("${auth.refresh.max-sessions-per-user:10}") int maxSessionsPerUser) {
        this.redis = redis;
        this.clock = clock;
        this.maxSessionsPerUser = Math.max(1, maxSessionsPerUser);
    }

    public String newSessionId() {
        return UUID.randomUUID().toString();
    }

    private static String key(long userId) {
        return KEY_PREFIX + userId;
    }

    static String sha256(String token) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(token.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    /** 로그인: 이 기기 세션 등록(다른 기기 세션은 그대로). */
    public void admit(long userId, String sessionId, String refreshToken, long expiresAtMs) {
        redis.execute(ADMIT, List.of(key(userId)), String.valueOf(clock.millis()), sessionId,
                sha256(refreshToken) + ":" + expiresAtMs, String.valueOf(expiresAtMs), String.valueOf(maxSessionsPerUser));
    }

    /** 갱신: 저장된 토큰과 같을 때만 새 토큰으로 교체. 없음·만료·불일치(이미 교체된 토큰)면 false. */
    public boolean rotate(long userId, String sessionId, String oldRefreshToken, String newRefreshToken, long newExpiresAtMs) {
        Long ok = redis.execute(ROTATE, List.of(key(userId)), String.valueOf(clock.millis()), sessionId,
                sha256(oldRefreshToken), sha256(newRefreshToken) + ":" + newExpiresAtMs, String.valueOf(newExpiresAtMs));
        return ok != null && ok == 1L;
    }

    /** 로그아웃: 이 기기 세션만 폐기. */
    public void revoke(long userId, String sessionId) {
        if (sessionId != null) {
            redis.opsForHash().delete(key(userId), sessionId);
        }
    }

    /** 비밀번호 변경 등: 모든 기기 세션 폐기. */
    public void revokeAll(long userId) {
        redis.delete(key(userId));
    }

    public int activeSessionCount(long userId) {
        long now = clock.millis();
        Map<Object, Object> all = redis.opsForHash().entries(key(userId));
        return (int) all.values().stream()
                .map(String::valueOf)
                .filter(v -> {
                    int i = v.lastIndexOf(':');
                    try {
                        return i > 0 && Long.parseLong(v.substring(i + 1)) > now;
                    } catch (NumberFormatException e) {
                        return false;
                    }
                })
                .count();
    }
}
