package com.studybridge.api.security.jwt;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.studybridge.api.security.exhibit.ExhibitSessionService;
import java.util.List;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.userdetails.User;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.test.util.ReflectionTestUtils;

/** Bearer 로 refresh 토큰을 보내면 인증되지 않는다. access 토큰은 인증되고 이 기기 세션 id 를 요청에 남긴다(로그아웃용). */
class JwtAuthenticationFilterTokenTypeTest {

    private JwtTokenProvider jwt;
    private JwtAuthenticationFilter filter;

    @BeforeEach
    void setUp() {
        UserDetailsService uds = mock(UserDetailsService.class);
        when(uds.loadUserByUsername(anyString())).thenReturn(
                new User("a@x.test", "", List.of(new SimpleGrantedAuthority("ROLE_USER"))));
        jwt = new JwtTokenProvider(uds);
        ReflectionTestUtils.setField(jwt, "secretKeyString", "unit-test-secret-0123456789abcdef-0123456789abcdef");
        ReflectionTestUtils.setField(jwt, "tokenValidityInMilliseconds", 30 * 60_000L);
        ReflectionTestUtils.setField(jwt, "refreshTokenValidityInMilliseconds", 7L * 24 * 3600_000L);
        ReflectionTestUtils.setField(jwt, "issuer", "studybridge");
        jwt.init();
        ExhibitSessionService exhibit = mock(ExhibitSessionService.class);
        when(exhibit.allowsAccess(any(), any(), any())).thenReturn(true);
        filter = new JwtAuthenticationFilter(jwt, exhibit);
    }

    @AfterEach
    void clear() {
        SecurityContextHolder.clearContext();
    }

    private MockHttpServletRequest run(String token) throws Exception {
        MockHttpServletRequest req = new MockHttpServletRequest("GET", "/api/folders");
        req.addHeader("Authorization", "Bearer " + token);
        filter.doFilter(req, new MockHttpServletResponse(), new MockFilterChain());
        return req;
    }

    @Test
    void refreshTokenIsNotAcceptedAsBearer() throws Exception {
        run(jwt.createRefreshToken(1L, "a@x.test", "dev-1"));
        assertNull(SecurityContextHolder.getContext().getAuthentication());
    }

    @Test
    void accessTokenAuthenticatesAndExposesDeviceSession() throws Exception {
        MockHttpServletRequest req = run(jwt.createAccessToken(1L, "a@x.test", "dev-1"));
        assertNotNull(SecurityContextHolder.getContext().getAuthentication());
        assertEquals("dev-1", req.getAttribute(JwtAuthenticationFilter.DEVICE_SESSION_ATTRIBUTE));
    }
}
