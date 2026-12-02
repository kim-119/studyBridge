package com.studybridge.api.security.jwt;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;

import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import java.nio.charset.StandardCharsets;
import java.util.Date;
import javax.crypto.SecretKey;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.test.util.ReflectionTestUtils;

/**
 * 토큰 유형(access/refresh)·발급자·만료·서명 계약.
 *  - access 와 refresh 를 typ 로 구분하고, refresh 토큰은 일반 API 인증(Bearer)에 쓸 수 없다.
 *  - refresh 토큰은 jti 로 매번 다르다(같은 초에 발급해도 동일 문자열이 아니다).
 *  - 전환기: 이번 배포 이전에 발급된 typ 없는(레거시) 토큰은 수명이 access TTL 이하일 때만 access 로 인정한다
 *    (레거시 7일 refresh 토큰을 Bearer 로 쓰는 것을 막고, 배포 직후 로그인 중인 사용자는 끊기지 않게).
 */
class JwtTokenTypeTest {

    private static final String SECRET = "unit-test-secret-0123456789abcdef-0123456789abcdef";
    private static final long ACCESS_TTL = 30 * 60_000L;
    private JwtTokenProvider jwt;
    private SecretKey key;

    @BeforeEach
    void setUp() {
        jwt = new JwtTokenProvider(mock(UserDetailsService.class));
        ReflectionTestUtils.setField(jwt, "secretKeyString", SECRET);
        ReflectionTestUtils.setField(jwt, "tokenValidityInMilliseconds", ACCESS_TTL);
        ReflectionTestUtils.setField(jwt, "refreshTokenValidityInMilliseconds", 7L * 24 * 3600_000L);
        ReflectionTestUtils.setField(jwt, "issuer", "studybridge");
        jwt.init();
        key = Keys.hmacShaKeyFor(SECRET.getBytes(StandardCharsets.UTF_8));
    }

    private String legacy(long lifetimeMs) {
        Date now = new Date();
        return Jwts.builder().subject("a@x.test").claim("userId", 1L).issuedAt(now)
                .expiration(new Date(now.getTime() + lifetimeMs)).signWith(key, Jwts.SIG.HS256).compact();
    }

    @Test
    void accessTokenCarriesTypeIssuerAndDeviceSession() {
        String access = jwt.createAccessToken(1L, "a@x.test", "dev-1");
        JwtTokenProvider.TokenClaims c = jwt.getTokenClaims(access);
        assertEquals(JwtTokenProvider.TOKEN_TYPE_ACCESS, c.type());
        assertEquals("studybridge", c.issuer());
        assertEquals("dev-1", c.deviceSessionId());
        assertNull(c.sessionId(), "체험 계정 sid 와 섞이지 않는다");
        assertTrue(jwt.validateAccessToken(access));
        assertFalse(jwt.validateRefreshToken(access), "access 토큰으로 refresh 할 수 없다");
    }

    @Test
    void refreshTokenIsTypedUniqueAndNotAnAccessToken() {
        String r1 = jwt.createRefreshToken(1L, "a@x.test", "dev-1");
        String r2 = jwt.createRefreshToken(1L, "a@x.test", "dev-1");
        assertNotEquals(r1, r2, "같은 초에 발급해도 jti 로 서로 다르다");
        JwtTokenProvider.TokenClaims c = jwt.getTokenClaims(r1);
        assertEquals(JwtTokenProvider.TOKEN_TYPE_REFRESH, c.type());
        assertEquals("dev-1", c.deviceSessionId());
        assertTrue(jwt.validateRefreshToken(r1));
        assertFalse(jwt.validateAccessToken(r1), "refresh 토큰은 Bearer 인증에 쓸 수 없다");
    }

    @Test
    void exhibitTokensAreTypedToo() {
        String access = jwt.createToken(1L, "test1@x.test", "sid-1");
        String refresh = jwt.createRefreshToken(1L, "test1@x.test", "sid-1", new Date(System.currentTimeMillis() + 3600_000L));
        assertTrue(jwt.validateAccessToken(access));
        assertFalse(jwt.validateAccessToken(refresh));
        assertTrue(jwt.validateRefreshToken(refresh));
        assertEquals("sid-1", jwt.getTokenClaims(refresh).sessionId());
    }

    @Test
    void legacyShortLivedTokenStillAcceptedAsAccessDuringTransition() {
        assertTrue(jwt.validateAccessToken(legacy(ACCESS_TTL)));
    }

    @Test
    void legacyLongLivedRefreshTokenRejectedAsAccess() {
        String legacyRefresh = legacy(7L * 24 * 3600_000L);
        assertFalse(jwt.validateAccessToken(legacyRefresh));
        assertTrue(jwt.validateRefreshToken(legacyRefresh), "레거시 refresh 는 /refresh 에서 DB 대조로 한 번 교환 가능");
    }

    @Test
    void wrongIssuerExpiredAndTamperedAreRejected() {
        Date now = new Date();
        String evil = Jwts.builder().subject("a@x.test").claim("typ", "access").issuer("evil").issuedAt(now)
                .expiration(new Date(now.getTime() + 60_000)).signWith(key, Jwts.SIG.HS256).compact();
        assertFalse(jwt.validateAccessToken(evil));

        String expired = Jwts.builder().subject("a@x.test").claim("typ", "access").issuer("studybridge")
                .issuedAt(new Date(now.getTime() - 120_000)).expiration(new Date(now.getTime() - 60_000))
                .signWith(key, Jwts.SIG.HS256).compact();
        assertFalse(jwt.validateAccessToken(expired));

        String ok = jwt.createAccessToken(1L, "a@x.test", "dev-1");
        String tampered = ok.substring(0, ok.length() - 3) + (ok.endsWith("AAA") ? "BBB" : "AAA");
        assertFalse(jwt.validateAccessToken(tampered));
    }
}
