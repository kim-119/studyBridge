package com.studybridge.api.security.jwt;

import io.jsonwebtoken.Claims;
import io.jsonwebtoken.ClaimsBuilder;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import jakarta.annotation.PostConstruct;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.stereotype.Component;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.util.Date;
import java.util.UUID;

/**
 * JWT 발급·검증.
 *  - typ 클레임으로 access / refresh 를 구분한다. refresh 토큰은 일반 API 인증(Bearer)에 쓸 수 없다.
 *  - iss(발급자) 를 넣고 검증한다. refresh 토큰은 jti 로 매번 다르다.
 *  - dsid(기기 세션 id) 는 일반 계정의 기기별 refresh 세션(RefreshSessionService)을 가리킨다. sid 는 체험 계정 슬롯 전용(기존).
 *  - 전환기 호환: typ 이 없는 레거시 토큰(이번 변경 이전 발급)은 수명(exp-iat)이 access TTL 이하일 때만 access 로 인정한다.
 *    레거시 refresh(7일)는 Bearer 로 거부되고, /refresh 에서 DB 대조로 한 번 교환되어 새 형식으로 옮겨진다.
 */
@Component
public class JwtTokenProvider {

    public static final String SESSION_ID_CLAIM = "sid";
    public static final String DEVICE_SESSION_CLAIM = "dsid";
    public static final String TOKEN_TYPE_CLAIM = "typ";
    public static final String TOKEN_TYPE_ACCESS = "access";
    public static final String TOKEN_TYPE_REFRESH = "refresh";
    /** 레거시(typ 없음) 토큰을 access 로 볼 때 허용하는 수명 여유(시계 오차 등). */
    private static final long LEGACY_ACCESS_SLACK_MS = 60_000L;

    @Value("${jwt.secret}")
    private String secretKeyString;

    @Value("${jwt.expiration-ms}")
    private long tokenValidityInMilliseconds;

    @Value("${jwt.refresh-expiration-ms:604800000}")
    private long refreshTokenValidityInMilliseconds;

    @Value("${jwt.issuer:studybridge}")
    private String issuer;

    private SecretKey key;
    private final UserDetailsService userDetailsService;

    public JwtTokenProvider(UserDetailsService userDetailsService) {
        this.userDetailsService = userDetailsService;
    }

    // 서명키는 환경변수 JWT_SECRET 으로만 주입한다(application.yml 기본값 없음).
    // 없거나 HS256 최소 길이(32바이트)보다 짧으면 기동을 실패시킨다 — 약한/공개 키로 뜨는 것보다 안전하다.
    @PostConstruct
    protected void init() {
        if (secretKeyString == null || secretKeyString.isBlank()) {
            throw new IllegalStateException("JWT_SECRET 이 설정되지 않았습니다. 운영 비밀 파일로 주입해야 합니다.");
        }
        byte[] secretBytes = secretKeyString.getBytes(StandardCharsets.UTF_8);
        if (secretBytes.length < 32) {
            throw new IllegalStateException("JWT_SECRET 은 HS256 요구사항상 32바이트 이상이어야 합니다.");
        }
        this.key = Keys.hmacShaKeyFor(secretBytes);
        if (issuer == null || issuer.isBlank()) {
            issuer = "studybridge";
        }
        if (refreshTokenValidityInMilliseconds <= 0) {
            refreshTokenValidityInMilliseconds = 604_800_000L; // 7일
        }
    }

    public long getRefreshTokenValidityInMilliseconds() {
        return refreshTokenValidityInMilliseconds;
    }

    // ── 발급 ─────────────────────────────────────────────────────────────

    /** access 토큰(기기 세션 없음 — 하위 호환용). */
    public String createToken(Long userId, String email) {
        return buildAccess(userId, email, null, null);
    }

    /** 체험 계정 access 토큰(sid = 기기 슬롯). */
    public String createToken(Long userId, String email, String sessionId) {
        return buildAccess(userId, email, sessionId, null);
    }

    /** 일반 계정 access 토큰(dsid = 기기별 refresh 세션 — 로그아웃 시 이 기기만 폐기). */
    public String createAccessToken(Long userId, String email, String deviceSessionId) {
        return buildAccess(userId, email, null, deviceSessionId);
    }

    private String buildAccess(Long userId, String email, String sessionId, String deviceSessionId) {
        ClaimsBuilder builder = Jwts.claims().subject(email).add("userId", userId).add(TOKEN_TYPE_CLAIM, TOKEN_TYPE_ACCESS);
        if (sessionId != null) {
            builder.add(SESSION_ID_CLAIM, sessionId);
        }
        if (deviceSessionId != null) {
            builder.add(DEVICE_SESSION_CLAIM, deviceSessionId);
        }
        Date now = new Date();
        return Jwts.builder()
                .claims(builder.build())
                .issuer(issuer)
                .issuedAt(now)
                .expiration(new Date(now.getTime() + tokenValidityInMilliseconds))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }

    /** refresh 토큰(기기 세션 없음 — 하위 호환용). */
    public String createRefreshToken(Long userId, String email) {
        return buildRefresh(userId, email, null, null, null);
    }

    /** 일반 계정 기기별 refresh 토큰. */
    public String createRefreshToken(Long userId, String email, String deviceSessionId) {
        return buildRefresh(userId, email, null, deviceSessionId, null);
    }

    /** 체험 계정 리프레시 토큰: sid 를 담고, 만료는 세션 절대 만료 시각(리프레시로 연장되지 않음). */
    public String createRefreshToken(Long userId, String email, String sessionId, Date expiresAt) {
        return buildRefresh(userId, email, sessionId, null, expiresAt);
    }

    private String buildRefresh(Long userId, String email, String sessionId, String deviceSessionId, Date expiresAt) {
        ClaimsBuilder builder = Jwts.claims().subject(email).add("userId", userId).add(TOKEN_TYPE_CLAIM, TOKEN_TYPE_REFRESH);
        if (sessionId != null) {
            builder.add(SESSION_ID_CLAIM, sessionId);
        }
        if (deviceSessionId != null) {
            builder.add(DEVICE_SESSION_CLAIM, deviceSessionId);
        }
        Date now = new Date();
        return Jwts.builder()
                .claims(builder.build())
                .id(UUID.randomUUID().toString())
                .issuer(issuer)
                .issuedAt(now)
                .expiration(expiresAt != null ? expiresAt : new Date(now.getTime() + refreshTokenValidityInMilliseconds))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }

    // ── 검증 ─────────────────────────────────────────────────────────────

    /** 서명·만료를 검증한 토큰의 식별 claim. type/issuer 가 null 이면 레거시 토큰. */
    public record TokenClaims(String email, Long userId, String sessionId, Date expiresAt,
                              String type, String issuer, String deviceSessionId, Date issuedAt) {
        public boolean isLegacy() {
            return type == null;
        }
    }

    public TokenClaims getTokenClaims(String token) {
        Claims claims = getClaims(token);
        Object uid = claims.get("userId");
        return new TokenClaims(claims.getSubject(),
                uid instanceof Number n ? n.longValue() : null,
                claims.get(SESSION_ID_CLAIM, String.class),
                claims.getExpiration(),
                claims.get(TOKEN_TYPE_CLAIM, String.class),
                claims.getIssuer(),
                claims.get(DEVICE_SESSION_CLAIM, String.class),
                claims.getIssuedAt());
    }

    // 토큰으로부터 인증 정보 추출
    public Authentication getAuthentication(String token) {
        String email = getClaims(token).getSubject();
        UserDetails userDetails = userDetailsService.loadUserByUsername(email);
        return new UsernamePasswordAuthenticationToken(userDetails, "", userDetails.getAuthorities());
    }

    /** 서명·만료만 확인(유형 무관). 유형이 중요한 곳은 validateAccessToken / validateRefreshToken 을 쓴다. */
    public boolean validateToken(String token) {
        return parseValid(token) != null;
    }

    /** 일반 API 인증(Bearer)용: typ=access + 발급자 일치, 또는 수명이 access TTL 이하인 레거시 토큰. */
    public boolean validateAccessToken(String token) {
        TokenClaims c = parseValid(token);
        if (c == null) {
            return false;
        }
        if (c.isLegacy()) {
            return c.issuedAt() != null
                    && c.expiresAt().getTime() - c.issuedAt().getTime() <= tokenValidityInMilliseconds + LEGACY_ACCESS_SLACK_MS;
        }
        return TOKEN_TYPE_ACCESS.equals(c.type()) && issuer.equals(c.issuer());
    }

    /** /api/users/refresh 용: typ=refresh + 발급자 일치, 또는 레거시 토큰(호출측이 DB·체험 슬롯과 대조). access 토큰은 거부. */
    public boolean validateRefreshToken(String token) {
        TokenClaims c = parseValid(token);
        if (c == null) {
            return false;
        }
        if (c.isLegacy()) {
            return true;
        }
        return TOKEN_TYPE_REFRESH.equals(c.type()) && issuer.equals(c.issuer());
    }

    private TokenClaims parseValid(String token) {
        try {
            TokenClaims c = getTokenClaims(token);
            return c.expiresAt() != null && c.expiresAt().after(new Date()) ? c : null;
        } catch (Exception e) {
            return null;
        }
    }

    private Claims getClaims(String token) {
        return Jwts.parser()
                .verifyWith(key)
                .build()
                .parseSignedClaims(token)
                .getPayload();
    }
}
