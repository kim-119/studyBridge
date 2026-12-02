-- StudyBridge 초기화 DDL (자동 생성: tools/gen_schema_sql.py — 직접 수정 금지)
-- 원천: 운영 RDS PostgreSQL 16.14 구조 덤프(2026-11-25, 읽기 전용 pg_dump --schema-only, 데이터 없음)
-- 포함: 스키마 public·ai·rag, 테이블·PK·FK·UNIQUE·CHECK·인덱스(HNSW 포함)·시퀀스. 운영에 VIEW/함수/트리거는 0개.
-- 제외: materials_backup_planner_pollution_20260623(운영 장애 대응 백업 사본), vector 확장(01-extensions.sql)
-- 코드 호환 패치 2건(운영 구조가 코드보다 좁아 기능 실패): materials.material_type CHECK 에 MINDMAP 추가,
--   roadmap_steps.description varchar(255)→text. 근거·실측은 docs/DATABASE.md, 기존 DB 용은 database/patches/001-code-compat.sql
-- 소유자: studybridge_app(00-roles.sh 가 만든 앱 전용 역할). 새 데이터 볼륨 최초 기동 때 1회만 실행된다.
\set ON_ERROR_STOP on
SET ROLE studybridge_app;

--
-- PostgreSQL database dump
--


-- Dumped from database version 16.14 (Debian 16.14-1.pgdg12+1)
-- Dumped by pg_dump version 16.14 (Debian 16.14-1.pgdg12+1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: ai; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA ai;


--
-- Name: rag; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA rag;


--
-- Name: agent_turn; Type: TABLE; Schema: ai; Owner: -
--

CREATE TABLE ai.agent_turn (
    turn_id uuid DEFAULT gen_random_uuid() NOT NULL,
    session_id uuid NOT NULL,
    agent_name character varying(50) NOT NULL,
    turn_index integer NOT NULL,
    input_data jsonb,
    output_data jsonb,
    latency_ms integer,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: conversation_message; Type: TABLE; Schema: ai; Owner: -
--

CREATE TABLE ai.conversation_message (
    message_id uuid DEFAULT gen_random_uuid() NOT NULL,
    session_id uuid NOT NULL,
    sender_role character varying(20) NOT NULL,
    content text NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: conversation_session; Type: TABLE; Schema: ai; Owner: -
--

CREATE TABLE ai.conversation_session (
    session_id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id bigint NOT NULL,
    room_id bigint,
    material_id bigint,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: training_candidate; Type: TABLE; Schema: ai; Owner: -
--

CREATE TABLE ai.training_candidate (
    candidate_id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_query text NOT NULL,
    ai_response text NOT NULL,
    feedback_score integer,
    is_exported boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: training_export_job; Type: TABLE; Schema: ai; Owner: -
--

CREATE TABLE ai.training_export_job (
    export_id uuid DEFAULT gen_random_uuid() NOT NULL,
    exported_count integer NOT NULL,
    file_url character varying(255),
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: validation_job; Type: TABLE; Schema: ai; Owner: -
--

CREATE TABLE ai.validation_job (
    job_id uuid DEFAULT gen_random_uuid() NOT NULL,
    message_id uuid NOT NULL,
    validator_name character varying(50) NOT NULL,
    is_valid boolean NOT NULL,
    score numeric(5,2),
    reason text,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: agent_chat_rooms; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.agent_chat_rooms (
    agent_room_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    room_name character varying(100) NOT NULL,
    user_id bigint NOT NULL,
    learning_mode character varying(20),
    mode_config_json text
);


--
-- Name: agent_chat_rooms_agent_room_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.agent_chat_rooms_agent_room_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: agent_chat_rooms_agent_room_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.agent_chat_rooms_agent_room_id_seq OWNED BY public.agent_chat_rooms.agent_room_id;


--
-- Name: agents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.agents (
    agent_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    goal character varying(200),
    name character varying(30) NOT NULL,
    persona character varying(1000) NOT NULL,
    role character varying(50) NOT NULL,
    tone character varying(100),
    agent_room_id bigint NOT NULL
);


--
-- Name: agents_agent_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.agents_agent_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: agents_agent_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.agents_agent_id_seq OWNED BY public.agents.agent_id;


--
-- Name: blog_comments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.blog_comments (
    comment_id bigint NOT NULL,
    content text NOT NULL,
    created_at timestamp(6) without time zone,
    updated_at timestamp(6) without time zone,
    user_id bigint NOT NULL,
    blog_id bigint NOT NULL
);


--
-- Name: blog_comments_comment_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.blog_comments_comment_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: blog_comments_comment_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.blog_comments_comment_id_seq OWNED BY public.blog_comments.comment_id;


--
-- Name: blog_likes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.blog_likes (
    like_id bigint NOT NULL,
    blog_id bigint NOT NULL,
    user_id bigint NOT NULL
);


--
-- Name: blog_likes_like_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.blog_likes_like_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: blog_likes_like_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.blog_likes_like_id_seq OWNED BY public.blog_likes.like_id;


--
-- Name: blogs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.blogs (
    blog_id bigint NOT NULL,
    content text NOT NULL,
    created_at timestamp(6) without time zone,
    image_s3_key character varying(255),
    pdf_s3_key character varying(255),
    title character varying(200) NOT NULL,
    updated_at timestamp(6) without time zone,
    user_id bigint NOT NULL
);


--
-- Name: blogs_blog_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.blogs_blog_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: blogs_blog_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.blogs_blog_id_seq OWNED BY public.blogs.blog_id;


--
-- Name: chat_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.chat_messages (
    message_id bigint NOT NULL,
    content text NOT NULL,
    created_at timestamp(6) without time zone,
    sender character varying(255) NOT NULL,
    agent_id bigint,
    agent_room_id bigint NOT NULL,
    process_steps_json text,
    agent_index integer,
    event_id character varying(96),
    knowledge_level_key character varying(20),
    mode character varying(40),
    personality_key character varying(20),
    request_id character varying(64),
    stage character varying(40),
    status character varying(20),
    turn_id character varying(64)
);


--
-- Name: chat_messages_message_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.chat_messages_message_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: chat_messages_message_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.chat_messages_message_id_seq OWNED BY public.chat_messages.message_id;


--
-- Name: folders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.folders (
    folder_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    name character varying(200) NOT NULL,
    parent_id bigint,
    updated_at timestamp(6) without time zone,
    user_id bigint NOT NULL,
    domain character varying(40)
);


--
-- Name: folders_folder_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.folders_folder_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: folders_folder_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.folders_folder_id_seq OWNED BY public.folders.folder_id;


--
-- Name: group_chat_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_chat_messages (
    message_id bigint NOT NULL,
    content text NOT NULL,
    created_at timestamp(6) without time zone,
    role character varying(255) NOT NULL,
    sender_id character varying(255) NOT NULL,
    sender_name character varying(255) NOT NULL,
    group_study_id bigint NOT NULL
);


--
-- Name: group_chat_messages_message_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_chat_messages_message_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_chat_messages_message_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_chat_messages_message_id_seq OWNED BY public.group_chat_messages.message_id;


--
-- Name: group_studies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_studies (
    group_study_id bigint NOT NULL,
    capacity integer NOT NULL,
    cover_image_key character varying(300),
    created_at timestamp(6) without time zone,
    current_count integer NOT NULL,
    description text NOT NULL,
    end_date date NOT NULL,
    hashtags character varying(200),
    is_public boolean NOT NULL,
    start_date date NOT NULL,
    status character varying(20) NOT NULL,
    title character varying(100) NOT NULL,
    updated_at timestamp(6) without time zone,
    leader_id bigint NOT NULL,
    study_type character varying(20) DEFAULT 'GENERAL'::character varying NOT NULL,
    target_study_minutes integer DEFAULT 240 NOT NULL,
    join_question_enabled boolean DEFAULT false NOT NULL,
    join_question character varying(200),
    nickname_rule_enabled boolean DEFAULT false NOT NULL,
    nickname_rule character varying(100),
    study_icon_id character varying(50),
    CONSTRAINT group_studies_status_check CHECK (((status)::text = ANY (ARRAY[('RECRUITING'::character varying)::text, ('ACTIVE'::character varying)::text, ('COMPLETED'::character varying)::text]))),
    CONSTRAINT group_studies_study_type_check CHECK (((study_type)::text = ANY (ARRAY[('GENERAL'::character varying)::text, ('CAM'::character varying)::text])))
);


--
-- Name: group_studies_group_study_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_studies_group_study_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_studies_group_study_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_studies_group_study_id_seq OWNED BY public.group_studies.group_study_id;


--
-- Name: group_study_attendances; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_study_attendances (
    group_study_attendance_id bigint NOT NULL,
    check_in_time timestamp(6) without time zone NOT NULL,
    check_out_time timestamp(6) without time zone,
    attendance_date date NOT NULL,
    status character varying(20) NOT NULL,
    study_duration_seconds bigint NOT NULL,
    group_study_id bigint NOT NULL,
    user_id bigint NOT NULL,
    last_active_at timestamp(6) without time zone
);


--
-- Name: group_study_attendances_group_study_attendance_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_study_attendances_group_study_attendance_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_study_attendances_group_study_attendance_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_study_attendances_group_study_attendance_id_seq OWNED BY public.group_study_attendances.group_study_attendance_id;


--
-- Name: group_study_invitations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_study_invitations (
    group_study_invitation_id bigint NOT NULL,
    active boolean NOT NULL,
    created_at timestamp(6) without time zone,
    expires_at timestamp(6) without time zone,
    max_uses integer,
    token character varying(64) NOT NULL,
    used_count integer NOT NULL,
    created_by bigint NOT NULL,
    group_study_id bigint NOT NULL
);


--
-- Name: group_study_invitations_group_study_invitation_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_study_invitations_group_study_invitation_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_study_invitations_group_study_invitation_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_study_invitations_group_study_invitation_id_seq OWNED BY public.group_study_invitations.group_study_invitation_id;


--
-- Name: group_study_join_applications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_study_join_applications (
    group_study_join_application_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    introduction text NOT NULL,
    status character varying(20) NOT NULL,
    group_study_id bigint NOT NULL,
    user_id bigint NOT NULL,
    join_answer text,
    nickname character varying(30),
    CONSTRAINT group_study_join_applications_status_check CHECK (((status)::text = ANY (ARRAY[('PENDING'::character varying)::text, ('APPROVED'::character varying)::text, ('REJECTED'::character varying)::text])))
);


--
-- Name: group_study_join_applications_group_study_join_application__seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_study_join_applications_group_study_join_application__seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_study_join_applications_group_study_join_application__seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_study_join_applications_group_study_join_application__seq OWNED BY public.group_study_join_applications.group_study_join_application_id;


--
-- Name: group_study_materials; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_study_materials (
    group_study_material_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    file_size bigint NOT NULL,
    original_file_name character varying(255),
    s3key character varying(255) NOT NULL,
    title character varying(100) NOT NULL,
    group_study_id bigint NOT NULL,
    uploader_id bigint NOT NULL,
    content_type character varying(100)
);


--
-- Name: group_study_materials_group_study_material_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_study_materials_group_study_material_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_study_materials_group_study_material_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_study_materials_group_study_material_id_seq OWNED BY public.group_study_materials.group_study_material_id;


--
-- Name: group_study_members; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_study_members (
    group_study_member_id bigint NOT NULL,
    joined_at timestamp(6) without time zone,
    points integer NOT NULL,
    role character varying(20) NOT NULL,
    status character varying(20) NOT NULL,
    group_study_id bigint NOT NULL,
    user_id bigint NOT NULL,
    nickname character varying(30),
    CONSTRAINT group_study_members_role_check CHECK (((role)::text = ANY (ARRAY[('LEADER'::character varying)::text, ('MEMBER'::character varying)::text]))),
    CONSTRAINT group_study_members_status_check CHECK (((status)::text = ANY (ARRAY[('JOINED'::character varying)::text, ('KICKED'::character varying)::text])))
);


--
-- Name: group_study_members_group_study_member_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_study_members_group_study_member_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_study_members_group_study_member_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_study_members_group_study_member_id_seq OWNED BY public.group_study_members.group_study_member_id;


--
-- Name: group_study_quiz_questions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_study_quiz_questions (
    group_study_quiz_question_id bigint NOT NULL,
    correct_answer integer NOT NULL,
    options_json text NOT NULL,
    question text NOT NULL,
    time_limit_seconds integer NOT NULL,
    quiz_id bigint NOT NULL
);


--
-- Name: group_study_quiz_questions_group_study_quiz_question_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_study_quiz_questions_group_study_quiz_question_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_study_quiz_questions_group_study_quiz_question_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_study_quiz_questions_group_study_quiz_question_id_seq OWNED BY public.group_study_quiz_questions.group_study_quiz_question_id;


--
-- Name: group_study_quiz_session_answers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_study_quiz_session_answers (
    group_study_quiz_session_answer_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    graded_at timestamp(6) without time zone,
    is_correct boolean,
    points_awarded integer,
    question_id bigint NOT NULL,
    submitted_answer integer,
    submitted_at timestamp(6) without time zone,
    user_id bigint NOT NULL,
    session_id bigint NOT NULL
);


--
-- Name: group_study_quiz_session_answ_group_study_quiz_session_answ_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_study_quiz_session_answ_group_study_quiz_session_answ_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_study_quiz_session_answ_group_study_quiz_session_answ_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_study_quiz_session_answ_group_study_quiz_session_answ_seq OWNED BY public.group_study_quiz_session_answers.group_study_quiz_session_answer_id;


--
-- Name: group_study_quiz_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_study_quiz_sessions (
    group_study_quiz_session_id bigint NOT NULL,
    completed_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone,
    current_question_id bigint,
    current_question_index integer NOT NULL,
    next_question_at timestamp(6) without time zone,
    question_duration_seconds integer NOT NULL,
    question_ends_at timestamp(6) without time zone,
    question_order_json text NOT NULL,
    question_started_at timestamp(6) without time zone,
    quiz_title_snapshot character varying(255) NOT NULL,
    reveal_at timestamp(6) without time zone,
    status character varying(20) NOT NULL,
    updated_at timestamp(6) without time zone,
    version bigint,
    group_study_id bigint NOT NULL,
    quiz_id bigint NOT NULL,
    CONSTRAINT group_study_quiz_sessions_status_check CHECK (((status)::text = ANY (ARRAY[('QUESTION'::character varying)::text, ('REVEALING'::character varying)::text, ('COMPLETED'::character varying)::text, ('ABORTED'::character varying)::text])))
);


--
-- Name: group_study_quiz_sessions_group_study_quiz_session_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_study_quiz_sessions_group_study_quiz_session_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_study_quiz_sessions_group_study_quiz_session_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_study_quiz_sessions_group_study_quiz_session_id_seq OWNED BY public.group_study_quiz_sessions.group_study_quiz_session_id;


--
-- Name: group_study_quizzes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_study_quizzes (
    group_study_quiz_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    reward_points integer NOT NULL,
    title character varying(100) NOT NULL,
    creator_id bigint NOT NULL,
    group_study_id bigint NOT NULL
);


--
-- Name: group_study_quizzes_group_study_quiz_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_study_quizzes_group_study_quiz_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_study_quizzes_group_study_quiz_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_study_quizzes_group_study_quiz_id_seq OWNED BY public.group_study_quizzes.group_study_quiz_id;


--
-- Name: group_study_reports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_study_reports (
    group_study_report_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    reason text NOT NULL,
    group_study_id bigint NOT NULL,
    reported_user_id bigint,
    reporter_id bigint NOT NULL
);


--
-- Name: group_study_reports_group_study_report_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_study_reports_group_study_report_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_study_reports_group_study_report_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_study_reports_group_study_report_id_seq OWNED BY public.group_study_reports.group_study_report_id;


--
-- Name: inquiries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inquiries (
    id bigint NOT NULL,
    content text NOT NULL,
    created_at timestamp(6) without time zone,
    reply text,
    status character varying(20) NOT NULL,
    title character varying(255) NOT NULL,
    type character varying(255) NOT NULL,
    user_id bigint NOT NULL
);


--
-- Name: inquiries_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.inquiries_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: inquiries_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.inquiries_id_seq OWNED BY public.inquiries.id;


--
-- Name: learning_loop_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.learning_loop_events (
    id bigint NOT NULL,
    ai_output_json text,
    ai_output_summary text,
    created_at timestamp(6) without time zone,
    difficulty character varying(20),
    document_id bigint,
    event_type character varying(40) NOT NULL,
    input_text text,
    is_correct boolean,
    material_id bigint,
    planner_id bigint,
    question_id bigint,
    quiz_id bigint,
    recommend_review_in_days integer,
    recommended_review_date date,
    room_id bigint,
    score integer,
    source_id bigint,
    source_type character varying(20),
    updated_at timestamp(6) without time zone,
    user_action character varying(100),
    user_id bigint NOT NULL,
    user_memo text,
    wrong_note_id bigint,
    CONSTRAINT learning_loop_events_event_type_check CHECK (((event_type)::text = ANY (ARRAY[('MATERIAL_UPLOADED'::character varying)::text, ('MATERIAL_SUMMARY_GENERATED'::character varying)::text, ('MATERIAL_ROADMAP_GENERATED'::character varying)::text, ('MATERIAL_QUIZ_GENERATED'::character varying)::text, ('QUIZ_SUBMITTED'::character varying)::text, ('QUIZ_WRONG_ANSWERED'::character varying)::text, ('WRONG_NOTE_CREATED'::character varying)::text, ('SIMILAR_QUESTION_GENERATED'::character varying)::text, ('AI_EXPLANATION_GENERATED'::character varying)::text, ('REVIEW_SCHEDULE_RECOMMENDED'::character varying)::text, ('PLANNER_REVIEW_CREATED'::character varying)::text, ('STUDY_LOG_CREATED'::character varying)::text, ('AI_CHAT_ASKED'::character varying)::text, ('AI_CHAT_ANSWERED'::character varying)::text, ('AGENT_FIRST_ANSWER'::character varying)::text, ('AGENT_VALIDATION'::character varying)::text, ('AGENT_PEER_FEEDBACK'::character varying)::text, ('USER_FEEDBACK_SAVED'::character varying)::text]))),
    CONSTRAINT learning_loop_events_source_type_check CHECK (((source_type)::text = ANY (ARRAY[('MATERIAL'::character varying)::text, ('DOCUMENT'::character varying)::text, ('QUIZ'::character varying)::text, ('WRONG_NOTE'::character varying)::text, ('PLANNER'::character varying)::text, ('STUDY_LOG'::character varying)::text, ('AGENT_ROOM'::character varying)::text, ('GROUP_STUDY'::character varying)::text, ('CHAT'::character varying)::text])))
);


--
-- Name: learning_loop_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.learning_loop_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: learning_loop_events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.learning_loop_events_id_seq OWNED BY public.learning_loop_events.id;


--
-- Name: learning_recommendations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.learning_recommendations (
    recommendation_id bigint NOT NULL,
    accepted_planner_id bigint,
    completed_at timestamp(6) without time zone,
    contract_version character varying(20),
    created_at timestamp(6) without time zone,
    decided_at timestamp(6) without time zone,
    dedup_key character varying(200) NOT NULL,
    discard_reason character varying(60),
    evidence_json text,
    generator character varying(10) NOT NULL,
    material_id bigint,
    model_name character varying(80),
    model_provider character varying(40),
    planner_id bigint,
    presented_count integer NOT NULL,
    reason text,
    recommendation_type character varying(40) NOT NULL,
    request_id character varying(64),
    roadmap_key character varying(40),
    score_json text,
    source_kind character varying(20) NOT NULL,
    status character varying(20) NOT NULL,
    target_key character varying(60),
    title character varying(200) NOT NULL,
    updated_at timestamp(6) without time zone,
    user_id bigint NOT NULL,
    verification_note character varying(300),
    verification_required boolean NOT NULL,
    CONSTRAINT learning_recommendations_source_kind_check CHECK (((source_kind)::text = ANY (ARRAY[('USER_PLANNER'::character varying)::text, ('ROADMAP_PLANNER'::character varying)::text, ('DOCUMENT'::character varying)::text]))),
    CONSTRAINT learning_recommendations_status_check CHECK (((status)::text = ANY (ARRAY[('GENERATED'::character varying)::text, ('ACCEPTED'::character varying)::text, ('REJECTED'::character varying)::text, ('COMPLETED'::character varying)::text, ('DISCARDED'::character varying)::text])))
);


--
-- Name: learning_recommendations_recommendation_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.learning_recommendations_recommendation_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: learning_recommendations_recommendation_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.learning_recommendations_recommendation_id_seq OWNED BY public.learning_recommendations.recommendation_id;


--
-- Name: material_feedbacks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.material_feedbacks (
    feedback_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    feedback_data text,
    material_id bigint NOT NULL,
    updated_at timestamp(6) without time zone
);


--
-- Name: material_feedbacks_feedback_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.material_feedbacks_feedback_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: material_feedbacks_feedback_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.material_feedbacks_feedback_id_seq OWNED BY public.material_feedbacks.feedback_id;


--
-- Name: material_group_shares; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.material_group_shares (
    share_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    group_study_id bigint NOT NULL,
    material_id bigint NOT NULL,
    shared_by_user_id bigint NOT NULL
);


--
-- Name: material_group_shares_share_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.material_group_shares_share_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: material_group_shares_share_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.material_group_shares_share_id_seq OWNED BY public.material_group_shares.share_id;


--
-- Name: material_memos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.material_memos (
    memo_id bigint NOT NULL,
    content text,
    created_at timestamp(6) without time zone,
    updated_at timestamp(6) without time zone,
    material_id bigint NOT NULL
);


--
-- Name: material_memos_memo_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.material_memos_memo_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: material_memos_memo_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.material_memos_memo_id_seq OWNED BY public.material_memos.memo_id;


--
-- Name: material_questions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.material_questions (
    question_id bigint NOT NULL,
    ai_answer text,
    created_at timestamp(6) without time zone,
    user_question character varying(1000) NOT NULL,
    material_id bigint NOT NULL
);


--
-- Name: material_questions_question_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.material_questions_question_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: material_questions_question_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.material_questions_question_id_seq OWNED BY public.material_questions.question_id;


--
-- Name: material_quizzes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.material_quizzes (
    quiz_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    difficulty character varying(255),
    page_range character varying(255),
    question_count integer,
    quiz_data text,
    material_id bigint NOT NULL
);


--
-- Name: material_quizzes_quiz_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.material_quizzes_quiz_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: material_quizzes_quiz_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.material_quizzes_quiz_id_seq OWNED BY public.material_quizzes.quiz_id;


--
-- Name: material_study_note_analysis; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.material_study_note_analysis (
    id bigint NOT NULL,
    ai_study_questions_json text,
    core_contents_json text,
    core_object character varying(255),
    core_object_label character varying(255),
    created_at timestamp(6) without time zone,
    detailed_core_contents_json text,
    disclaimer text,
    document_overview text,
    domain character varying(255),
    domain_label character varying(255),
    error_message text,
    keywords_json text,
    limitations_json text,
    material_id bigint NOT NULL,
    status character varying(20) NOT NULL,
    study_points_json text,
    updated_at timestamp(6) without time zone,
    user_id bigint NOT NULL,
    wiki_summaries_json text,
    fallback boolean,
    fallback_reason character varying(255),
    page_summaries_json text
);


--
-- Name: material_study_note_analysis_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.material_study_note_analysis_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: material_study_note_analysis_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.material_study_note_analysis_id_seq OWNED BY public.material_study_note_analysis.id;


--
-- Name: material_summaries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.material_summaries (
    summary_id bigint NOT NULL,
    core_contents text,
    created_at timestamp(6) without time zone,
    overview text,
    material_id bigint NOT NULL
);


--
-- Name: material_summaries_summary_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.material_summaries_summary_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: material_summaries_summary_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.material_summaries_summary_id_seq OWNED BY public.material_summaries.summary_id;


--
-- Name: materials; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.materials (
    material_id bigint NOT NULL,
    extracted_text text,
    extraction_status character varying(255),
    file_size bigint,
    keywords character varying(1000),
    learning_content text,
    material_type character varying(255) NOT NULL,
    next_plan text,
    original_file_name character varying(255),
    s3_file_url character varying(500),
    stored_file_name character varying(255),
    study_date date,
    title character varying(255) NOT NULL,
    updated_at timestamp(6) without time zone,
    uploaded_at timestamp(6) without time zone,
    user_id bigint NOT NULL,
    folder_id bigint,
    content_json text,
    planner_id bigint,
    CONSTRAINT materials_extraction_status_check CHECK (((extraction_status)::text = ANY (ARRAY[('PENDING'::character varying)::text, ('SUCCESS'::character varying)::text, ('FAILED'::character varying)::text]))),
    CONSTRAINT materials_material_type_check CHECK (((material_type)::text = ANY (ARRAY['STUDY_LOG'::text, 'SYLLABUS'::text, 'PDF'::text, 'PLANNER'::text, 'REVIEW_NOTE'::text, 'MINDMAP'::text])))
);


--
-- Name: materials_material_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.materials_material_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: materials_material_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.materials_material_id_seq OWNED BY public.materials.material_id;


--
-- Name: mindmap_node_memo; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mindmap_node_memo (
    node_memo_id bigint NOT NULL,
    content text NOT NULL,
    created_at timestamp(6) without time zone,
    material_id bigint NOT NULL,
    node_id character varying(255) NOT NULL,
    node_label character varying(500),
    updated_at timestamp(6) without time zone,
    user_id bigint NOT NULL
);


--
-- Name: mindmap_node_memo_node_memo_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.mindmap_node_memo_node_memo_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: mindmap_node_memo_node_memo_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.mindmap_node_memo_node_memo_id_seq OWNED BY public.mindmap_node_memo.node_memo_id;


--
-- Name: plan_analysis; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.plan_analysis (
    analysis_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    material_id bigint NOT NULL,
    planner_id bigint,
    recommendation text,
    source_type character varying(20),
    summary text,
    updated_at timestamp(6) without time zone,
    user_id bigint NOT NULL,
    planner_analysis_json text
);


--
-- Name: plan_analysis_analysis_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.plan_analysis_analysis_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: plan_analysis_analysis_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.plan_analysis_analysis_id_seq OWNED BY public.plan_analysis.analysis_id;


--
-- Name: plan_analysis_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.plan_analysis_item (
    item_id bigint NOT NULL,
    analysis_id bigint NOT NULL,
    chunk_index integer,
    completed boolean NOT NULL,
    completed_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone,
    deleted boolean NOT NULL,
    deleted_at timestamp(6) without time zone,
    hidden boolean NOT NULL,
    order_index integer,
    page_number integer,
    source_text text,
    source_type character varying(20),
    text text,
    type character varying(20),
    updated_at timestamp(6) without time zone
);


--
-- Name: plan_analysis_item_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.plan_analysis_item_item_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: plan_analysis_item_item_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.plan_analysis_item_item_id_seq OWNED BY public.plan_analysis_item.item_id;


--
-- Name: planner_ai_result; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.planner_ai_result (
    id bigint NOT NULL,
    ai_questions text,
    created_at timestamp(6) without time zone,
    estimated_time character varying(100),
    expanded_goal text,
    expanded_todo text,
    planner_id bigint NOT NULL,
    reflection_prompts text,
    risk_points text,
    study_strategy text,
    today_checkpoints text,
    updated_at timestamp(6) without time zone,
    ai_feedback text,
    ai_summary text,
    next_actions text,
    refined_goal text,
    task_breakdown text,
    time_feedback text
);


--
-- Name: planner_ai_result_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.planner_ai_result_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: planner_ai_result_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.planner_ai_result_id_seq OWNED BY public.planner_ai_result.id;


--
-- Name: planners; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.planners (
    planner_id bigint NOT NULL,
    content text,
    created_at timestamp(6) without time zone,
    d_day character varying(50),
    day integer,
    day_of_week character varying(10),
    goal_time character varying(50),
    material_id bigint,
    month integer,
    net_study_time character varying(50),
    planner_date date,
    s3_key character varying(500),
    subject character varying(200),
    time_table_json text,
    title character varying(200) NOT NULL,
    tmi text,
    updated_at timestamp(6) without time zone,
    user_id bigint NOT NULL,
    wake_up_time character varying(50),
    year integer,
    priority character varying(20),
    study_type character varying(50),
    term character varying(50),
    source_material_id bigint,
    source_roadmap_id bigint,
    source_type character varying(30),
    checklist_json text,
    progress integer DEFAULT 0,
    completed_count integer DEFAULT 0,
    total_count integer DEFAULT 0,
    planner_status character varying(30) DEFAULT 'TODO'::character varying,
    estimated_minutes integer,
    keywords_json text,
    planner_metadata_json text,
    planner_type character varying(20),
    roadmap_day integer,
    roadmap_week integer,
    plan_analysis_json text,
    CONSTRAINT planners_planner_type_check CHECK (((planner_type)::text = ANY (ARRAY[('ROADMAP'::character varying)::text, ('USER'::character varying)::text])))
);


--
-- Name: planners_planner_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.planners_planner_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: planners_planner_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.planners_planner_id_seq OWNED BY public.planners.planner_id;


--
-- Name: refresh_tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.refresh_tokens (
    token_id bigint NOT NULL,
    email character varying(100) NOT NULL,
    expiry_date timestamp(6) without time zone NOT NULL,
    token character varying(500) NOT NULL
);


--
-- Name: refresh_tokens_token_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.refresh_tokens_token_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: refresh_tokens_token_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.refresh_tokens_token_id_seq OWNED BY public.refresh_tokens.token_id;


--
-- Name: reports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reports (
    report_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    details text,
    reason character varying(30) NOT NULL,
    report_type character varying(20) NOT NULL,
    status character varying(20) NOT NULL,
    updated_at timestamp(6) without time zone,
    reported_blog_id bigint,
    reported_user_id bigint,
    reporter_id bigint NOT NULL,
    reported_comment_id bigint,
    CONSTRAINT reports_reason_check CHECK (((reason)::text = ANY (ARRAY[('SPAM'::character varying)::text, ('ABUSE'::character varying)::text, ('INAPPROPRIATE_CONTENT'::character varying)::text, ('OTHER'::character varying)::text]))),
    CONSTRAINT reports_report_type_check CHECK (((report_type)::text = ANY (ARRAY[('USER'::character varying)::text, ('POST'::character varying)::text, ('COMMENT'::character varying)::text]))),
    CONSTRAINT reports_status_check CHECK (((status)::text = ANY (ARRAY[('PENDING'::character varying)::text, ('RESOLVED'::character varying)::text, ('REJECTED'::character varying)::text])))
);


--
-- Name: reports_report_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.reports_report_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: reports_report_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.reports_report_id_seq OWNED BY public.reports.report_id;


--
-- Name: review_notes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.review_notes (
    review_note_id bigint NOT NULL,
    archive_material_id bigint,
    created_at timestamp(6) without time zone,
    difficulty character varying(255),
    memo text,
    quiz_id bigint,
    retry_json text,
    s3_key character varying(500),
    source_material_id bigint NOT NULL,
    source_title character varying(255),
    title character varying(255) NOT NULL,
    user_id bigint NOT NULL,
    wrong_count integer,
    content_type character varying(100),
    file_name character varying(255),
    json_s3_key character varying(500),
    unanswered_count integer,
    ai_status character varying(20),
    recommend_review_in_days integer,
    recommended_review_date date,
    review_reason character varying(300),
    review_needed_text text,
    review_needed_at timestamp without time zone,
    retry_result_json text
);


--
-- Name: review_notes_review_note_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.review_notes_review_note_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: review_notes_review_note_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.review_notes_review_note_id_seq OWNED BY public.review_notes.review_note_id;


--
-- Name: roadmap_steps; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roadmap_steps (
    step_id bigint NOT NULL,
    description text,
    step_order integer NOT NULL,
    title character varying(255) NOT NULL,
    roadmap_id bigint
);


--
-- Name: roadmap_steps_step_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.roadmap_steps_step_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: roadmap_steps_step_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.roadmap_steps_step_id_seq OWNED BY public.roadmap_steps.step_id;


--
-- Name: roadmap_tasks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roadmap_tasks (
    task_id bigint NOT NULL,
    content character varying(1000) NOT NULL,
    is_completed boolean NOT NULL,
    task_order integer NOT NULL,
    step_id bigint
);


--
-- Name: roadmap_tasks_task_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.roadmap_tasks_task_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: roadmap_tasks_task_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.roadmap_tasks_task_id_seq OWNED BY public.roadmap_tasks.task_id;


--
-- Name: roadmaps; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roadmaps (
    roadmap_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    goal character varying(255),
    summary text,
    title character varying(255) NOT NULL,
    user_id bigint NOT NULL,
    material_id bigint,
    planner_id bigint,
    source_type character varying(20),
    roadmap_json text
);


--
-- Name: roadmaps_roadmap_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.roadmaps_roadmap_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: roadmaps_roadmap_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.roadmaps_roadmap_id_seq OWNED BY public.roadmaps.roadmap_id;


--
-- Name: socratic_review_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.socratic_review_sessions (
    id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    material_id bigint NOT NULL,
    recommend_review_in_days integer,
    recommended_review_date date,
    session_id character varying(100) NOT NULL,
    status character varying(20) NOT NULL,
    summary_for_planner text,
    title character varying(255),
    updated_at timestamp(6) without time zone,
    user_id bigint NOT NULL,
    weak_concepts_json text
);


--
-- Name: socratic_review_sessions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.socratic_review_sessions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: socratic_review_sessions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.socratic_review_sessions_id_seq OWNED BY public.socratic_review_sessions.id;


--
-- Name: study_journals; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.study_journals (
    id bigint NOT NULL,
    byte_size bigint,
    confidence double precision,
    content_hash character varying(64),
    content_type character varying(100),
    created_at timestamp(6) without time zone,
    deleted_at timestamp(6) without time zone,
    material_id bigint NOT NULL,
    relation_path character varying(300),
    relation_type character varying(40),
    s3_key character varying(500) NOT NULL,
    status character varying(20),
    type character varying(40) NOT NULL,
    updated_at timestamp(6) without time zone,
    user_id bigint NOT NULL,
    validation_category character varying(50),
    validation_decision character varying(30),
    CONSTRAINT study_journals_status_check CHECK (((status)::text = ANY (ARRAY[('ACTIVE'::character varying)::text, ('DELETED'::character varying)::text])))
);


--
-- Name: study_journals_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.study_journals_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: study_journals_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.study_journals_id_seq OWNED BY public.study_journals.id;


--
-- Name: timers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.timers (
    id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    duration_seconds bigint,
    end_time timestamp(6) without time zone,
    start_time timestamp(6) without time zone NOT NULL,
    status character varying(255) NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    user_id bigint NOT NULL,
    group_study_id bigint,
    last_heartbeat_at timestamp(6) without time zone,
    end_reason character varying(30),
    CONSTRAINT timers_status_check CHECK (((status)::text = ANY (ARRAY[('STARTED'::character varying)::text, ('PAUSED'::character varying)::text, ('COMPLETED'::character varying)::text, ('CANCELLED'::character varying)::text])))
);


--
-- Name: timers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.timers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: timers_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.timers_id_seq OWNED BY public.timers.id;


--
-- Name: todos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.todos (
    todo_id bigint NOT NULL,
    completed boolean NOT NULL,
    created_at timestamp(6) without time zone,
    end_date timestamp(6) without time zone,
    start_date timestamp(6) without time zone,
    text character varying(255) NOT NULL,
    user_id bigint NOT NULL,
    source_type character varying(30),
    source_id bigint,
    schedule_date date
);


--
-- Name: todos_todo_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.todos_todo_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: todos_todo_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.todos_todo_id_seq OWNED BY public.todos.todo_id;


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    user_id bigint NOT NULL,
    created_at timestamp(6) without time zone,
    display_name character varying(50) NOT NULL,
    email character varying(100) NOT NULL,
    is_subscribed boolean DEFAULT false NOT NULL,
    major character varying(50),
    password character varying(255) NOT NULL,
    photo_url character varying(255),
    status character varying(20),
    role character varying(20),
    suspension_end_date timestamp(6) without time zone,
    suspension_memo character varying(255),
    suspension_reason character varying(255)
);


--
-- Name: users_user_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_user_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_user_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_user_id_seq OWNED BY public.users.user_id;


--
-- Name: document_chunk; Type: TABLE; Schema: rag; Owner: -
--

CREATE TABLE rag.document_chunk (
    id bigint NOT NULL,
    material_id bigint NOT NULL,
    document_title text,
    chunk_index integer NOT NULL,
    page_start integer,
    page_end integer,
    content text NOT NULL,
    content_hash character varying(128),
    embedding_model character varying(100),
    metadata jsonb DEFAULT '{}'::jsonb,
    embedding public.vector(768) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: document_chunk_id_seq; Type: SEQUENCE; Schema: rag; Owner: -
--

CREATE SEQUENCE rag.document_chunk_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: document_chunk_id_seq; Type: SEQUENCE OWNED BY; Schema: rag; Owner: -
--

ALTER SEQUENCE rag.document_chunk_id_seq OWNED BY rag.document_chunk.id;


--
-- Name: rag_query_log; Type: TABLE; Schema: rag; Owner: -
--

CREATE TABLE rag.rag_query_log (
    id bigint NOT NULL,
    session_id bigint,
    user_id bigint,
    material_id bigint,
    query text NOT NULL,
    query_embedding public.vector(768),
    top_k integer DEFAULT 5 NOT NULL,
    retrieved_chunk_ids jsonb,
    similarity_scores jsonb,
    used_for_answer boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: rag_query_log_id_seq; Type: SEQUENCE; Schema: rag; Owner: -
--

CREATE SEQUENCE rag.rag_query_log_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rag_query_log_id_seq; Type: SEQUENCE OWNED BY; Schema: rag; Owner: -
--

ALTER SEQUENCE rag.rag_query_log_id_seq OWNED BY rag.rag_query_log.id;


--
-- Name: agent_chat_rooms agent_room_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_chat_rooms ALTER COLUMN agent_room_id SET DEFAULT nextval('public.agent_chat_rooms_agent_room_id_seq'::regclass);


--
-- Name: agents agent_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agents ALTER COLUMN agent_id SET DEFAULT nextval('public.agents_agent_id_seq'::regclass);


--
-- Name: blog_comments comment_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blog_comments ALTER COLUMN comment_id SET DEFAULT nextval('public.blog_comments_comment_id_seq'::regclass);


--
-- Name: blog_likes like_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blog_likes ALTER COLUMN like_id SET DEFAULT nextval('public.blog_likes_like_id_seq'::regclass);


--
-- Name: blogs blog_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blogs ALTER COLUMN blog_id SET DEFAULT nextval('public.blogs_blog_id_seq'::regclass);


--
-- Name: chat_messages message_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.chat_messages ALTER COLUMN message_id SET DEFAULT nextval('public.chat_messages_message_id_seq'::regclass);


--
-- Name: folders folder_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.folders ALTER COLUMN folder_id SET DEFAULT nextval('public.folders_folder_id_seq'::regclass);


--
-- Name: group_chat_messages message_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_chat_messages ALTER COLUMN message_id SET DEFAULT nextval('public.group_chat_messages_message_id_seq'::regclass);


--
-- Name: group_studies group_study_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_studies ALTER COLUMN group_study_id SET DEFAULT nextval('public.group_studies_group_study_id_seq'::regclass);


--
-- Name: group_study_attendances group_study_attendance_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_attendances ALTER COLUMN group_study_attendance_id SET DEFAULT nextval('public.group_study_attendances_group_study_attendance_id_seq'::regclass);


--
-- Name: group_study_invitations group_study_invitation_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_invitations ALTER COLUMN group_study_invitation_id SET DEFAULT nextval('public.group_study_invitations_group_study_invitation_id_seq'::regclass);


--
-- Name: group_study_join_applications group_study_join_application_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_join_applications ALTER COLUMN group_study_join_application_id SET DEFAULT nextval('public.group_study_join_applications_group_study_join_application__seq'::regclass);


--
-- Name: group_study_materials group_study_material_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_materials ALTER COLUMN group_study_material_id SET DEFAULT nextval('public.group_study_materials_group_study_material_id_seq'::regclass);


--
-- Name: group_study_members group_study_member_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_members ALTER COLUMN group_study_member_id SET DEFAULT nextval('public.group_study_members_group_study_member_id_seq'::regclass);


--
-- Name: group_study_quiz_questions group_study_quiz_question_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quiz_questions ALTER COLUMN group_study_quiz_question_id SET DEFAULT nextval('public.group_study_quiz_questions_group_study_quiz_question_id_seq'::regclass);


--
-- Name: group_study_quiz_session_answers group_study_quiz_session_answer_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quiz_session_answers ALTER COLUMN group_study_quiz_session_answer_id SET DEFAULT nextval('public.group_study_quiz_session_answ_group_study_quiz_session_answ_seq'::regclass);


--
-- Name: group_study_quiz_sessions group_study_quiz_session_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quiz_sessions ALTER COLUMN group_study_quiz_session_id SET DEFAULT nextval('public.group_study_quiz_sessions_group_study_quiz_session_id_seq'::regclass);


--
-- Name: group_study_quizzes group_study_quiz_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quizzes ALTER COLUMN group_study_quiz_id SET DEFAULT nextval('public.group_study_quizzes_group_study_quiz_id_seq'::regclass);


--
-- Name: group_study_reports group_study_report_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_reports ALTER COLUMN group_study_report_id SET DEFAULT nextval('public.group_study_reports_group_study_report_id_seq'::regclass);


--
-- Name: inquiries id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inquiries ALTER COLUMN id SET DEFAULT nextval('public.inquiries_id_seq'::regclass);


--
-- Name: learning_loop_events id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.learning_loop_events ALTER COLUMN id SET DEFAULT nextval('public.learning_loop_events_id_seq'::regclass);


--
-- Name: learning_recommendations recommendation_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.learning_recommendations ALTER COLUMN recommendation_id SET DEFAULT nextval('public.learning_recommendations_recommendation_id_seq'::regclass);


--
-- Name: material_feedbacks feedback_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_feedbacks ALTER COLUMN feedback_id SET DEFAULT nextval('public.material_feedbacks_feedback_id_seq'::regclass);


--
-- Name: material_group_shares share_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_group_shares ALTER COLUMN share_id SET DEFAULT nextval('public.material_group_shares_share_id_seq'::regclass);


--
-- Name: material_memos memo_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_memos ALTER COLUMN memo_id SET DEFAULT nextval('public.material_memos_memo_id_seq'::regclass);


--
-- Name: material_questions question_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_questions ALTER COLUMN question_id SET DEFAULT nextval('public.material_questions_question_id_seq'::regclass);


--
-- Name: material_quizzes quiz_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_quizzes ALTER COLUMN quiz_id SET DEFAULT nextval('public.material_quizzes_quiz_id_seq'::regclass);


--
-- Name: material_study_note_analysis id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_study_note_analysis ALTER COLUMN id SET DEFAULT nextval('public.material_study_note_analysis_id_seq'::regclass);


--
-- Name: material_summaries summary_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_summaries ALTER COLUMN summary_id SET DEFAULT nextval('public.material_summaries_summary_id_seq'::regclass);


--
-- Name: materials material_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.materials ALTER COLUMN material_id SET DEFAULT nextval('public.materials_material_id_seq'::regclass);


--
-- Name: mindmap_node_memo node_memo_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mindmap_node_memo ALTER COLUMN node_memo_id SET DEFAULT nextval('public.mindmap_node_memo_node_memo_id_seq'::regclass);


--
-- Name: plan_analysis analysis_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_analysis ALTER COLUMN analysis_id SET DEFAULT nextval('public.plan_analysis_analysis_id_seq'::regclass);


--
-- Name: plan_analysis_item item_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_analysis_item ALTER COLUMN item_id SET DEFAULT nextval('public.plan_analysis_item_item_id_seq'::regclass);


--
-- Name: planner_ai_result id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planner_ai_result ALTER COLUMN id SET DEFAULT nextval('public.planner_ai_result_id_seq'::regclass);


--
-- Name: planners planner_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planners ALTER COLUMN planner_id SET DEFAULT nextval('public.planners_planner_id_seq'::regclass);


--
-- Name: refresh_tokens token_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.refresh_tokens ALTER COLUMN token_id SET DEFAULT nextval('public.refresh_tokens_token_id_seq'::regclass);


--
-- Name: reports report_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reports ALTER COLUMN report_id SET DEFAULT nextval('public.reports_report_id_seq'::regclass);


--
-- Name: review_notes review_note_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_notes ALTER COLUMN review_note_id SET DEFAULT nextval('public.review_notes_review_note_id_seq'::regclass);


--
-- Name: roadmap_steps step_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roadmap_steps ALTER COLUMN step_id SET DEFAULT nextval('public.roadmap_steps_step_id_seq'::regclass);


--
-- Name: roadmap_tasks task_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roadmap_tasks ALTER COLUMN task_id SET DEFAULT nextval('public.roadmap_tasks_task_id_seq'::regclass);


--
-- Name: roadmaps roadmap_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roadmaps ALTER COLUMN roadmap_id SET DEFAULT nextval('public.roadmaps_roadmap_id_seq'::regclass);


--
-- Name: socratic_review_sessions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.socratic_review_sessions ALTER COLUMN id SET DEFAULT nextval('public.socratic_review_sessions_id_seq'::regclass);


--
-- Name: study_journals id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_journals ALTER COLUMN id SET DEFAULT nextval('public.study_journals_id_seq'::regclass);


--
-- Name: timers id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.timers ALTER COLUMN id SET DEFAULT nextval('public.timers_id_seq'::regclass);


--
-- Name: todos todo_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.todos ALTER COLUMN todo_id SET DEFAULT nextval('public.todos_todo_id_seq'::regclass);


--
-- Name: users user_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN user_id SET DEFAULT nextval('public.users_user_id_seq'::regclass);


--
-- Name: document_chunk id; Type: DEFAULT; Schema: rag; Owner: -
--

ALTER TABLE ONLY rag.document_chunk ALTER COLUMN id SET DEFAULT nextval('rag.document_chunk_id_seq'::regclass);


--
-- Name: rag_query_log id; Type: DEFAULT; Schema: rag; Owner: -
--

ALTER TABLE ONLY rag.rag_query_log ALTER COLUMN id SET DEFAULT nextval('rag.rag_query_log_id_seq'::regclass);


--
-- Name: agent_turn agent_turn_pkey; Type: CONSTRAINT; Schema: ai; Owner: -
--

ALTER TABLE ONLY ai.agent_turn
    ADD CONSTRAINT agent_turn_pkey PRIMARY KEY (turn_id);


--
-- Name: conversation_message conversation_message_pkey; Type: CONSTRAINT; Schema: ai; Owner: -
--

ALTER TABLE ONLY ai.conversation_message
    ADD CONSTRAINT conversation_message_pkey PRIMARY KEY (message_id);


--
-- Name: conversation_session conversation_session_pkey; Type: CONSTRAINT; Schema: ai; Owner: -
--

ALTER TABLE ONLY ai.conversation_session
    ADD CONSTRAINT conversation_session_pkey PRIMARY KEY (session_id);


--
-- Name: training_candidate training_candidate_pkey; Type: CONSTRAINT; Schema: ai; Owner: -
--

ALTER TABLE ONLY ai.training_candidate
    ADD CONSTRAINT training_candidate_pkey PRIMARY KEY (candidate_id);


--
-- Name: training_export_job training_export_job_pkey; Type: CONSTRAINT; Schema: ai; Owner: -
--

ALTER TABLE ONLY ai.training_export_job
    ADD CONSTRAINT training_export_job_pkey PRIMARY KEY (export_id);


--
-- Name: validation_job validation_job_pkey; Type: CONSTRAINT; Schema: ai; Owner: -
--

ALTER TABLE ONLY ai.validation_job
    ADD CONSTRAINT validation_job_pkey PRIMARY KEY (job_id);


--
-- Name: agent_chat_rooms agent_chat_rooms_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_chat_rooms
    ADD CONSTRAINT agent_chat_rooms_pkey PRIMARY KEY (agent_room_id);


--
-- Name: agents agents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agents
    ADD CONSTRAINT agents_pkey PRIMARY KEY (agent_id);


--
-- Name: blog_comments blog_comments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blog_comments
    ADD CONSTRAINT blog_comments_pkey PRIMARY KEY (comment_id);


--
-- Name: blog_likes blog_likes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blog_likes
    ADD CONSTRAINT blog_likes_pkey PRIMARY KEY (like_id);


--
-- Name: blogs blogs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blogs
    ADD CONSTRAINT blogs_pkey PRIMARY KEY (blog_id);


--
-- Name: chat_messages chat_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.chat_messages
    ADD CONSTRAINT chat_messages_pkey PRIMARY KEY (message_id);


--
-- Name: folders folders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.folders
    ADD CONSTRAINT folders_pkey PRIMARY KEY (folder_id);


--
-- Name: group_chat_messages group_chat_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_chat_messages
    ADD CONSTRAINT group_chat_messages_pkey PRIMARY KEY (message_id);


--
-- Name: group_studies group_studies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_studies
    ADD CONSTRAINT group_studies_pkey PRIMARY KEY (group_study_id);


--
-- Name: group_study_attendances group_study_attendances_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_attendances
    ADD CONSTRAINT group_study_attendances_pkey PRIMARY KEY (group_study_attendance_id);


--
-- Name: group_study_invitations group_study_invitations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_invitations
    ADD CONSTRAINT group_study_invitations_pkey PRIMARY KEY (group_study_invitation_id);


--
-- Name: group_study_join_applications group_study_join_applications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_join_applications
    ADD CONSTRAINT group_study_join_applications_pkey PRIMARY KEY (group_study_join_application_id);


--
-- Name: group_study_materials group_study_materials_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_materials
    ADD CONSTRAINT group_study_materials_pkey PRIMARY KEY (group_study_material_id);


--
-- Name: group_study_members group_study_members_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_members
    ADD CONSTRAINT group_study_members_pkey PRIMARY KEY (group_study_member_id);


--
-- Name: group_study_quiz_questions group_study_quiz_questions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quiz_questions
    ADD CONSTRAINT group_study_quiz_questions_pkey PRIMARY KEY (group_study_quiz_question_id);


--
-- Name: group_study_quiz_session_answers group_study_quiz_session_answers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quiz_session_answers
    ADD CONSTRAINT group_study_quiz_session_answers_pkey PRIMARY KEY (group_study_quiz_session_answer_id);


--
-- Name: group_study_quiz_sessions group_study_quiz_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quiz_sessions
    ADD CONSTRAINT group_study_quiz_sessions_pkey PRIMARY KEY (group_study_quiz_session_id);


--
-- Name: group_study_quizzes group_study_quizzes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quizzes
    ADD CONSTRAINT group_study_quizzes_pkey PRIMARY KEY (group_study_quiz_id);


--
-- Name: group_study_reports group_study_reports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_reports
    ADD CONSTRAINT group_study_reports_pkey PRIMARY KEY (group_study_report_id);


--
-- Name: inquiries inquiries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inquiries
    ADD CONSTRAINT inquiries_pkey PRIMARY KEY (id);


--
-- Name: learning_loop_events learning_loop_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.learning_loop_events
    ADD CONSTRAINT learning_loop_events_pkey PRIMARY KEY (id);


--
-- Name: learning_recommendations learning_recommendations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.learning_recommendations
    ADD CONSTRAINT learning_recommendations_pkey PRIMARY KEY (recommendation_id);


--
-- Name: material_feedbacks material_feedbacks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_feedbacks
    ADD CONSTRAINT material_feedbacks_pkey PRIMARY KEY (feedback_id);


--
-- Name: material_group_shares material_group_shares_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_group_shares
    ADD CONSTRAINT material_group_shares_pkey PRIMARY KEY (share_id);


--
-- Name: material_memos material_memos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_memos
    ADD CONSTRAINT material_memos_pkey PRIMARY KEY (memo_id);


--
-- Name: material_questions material_questions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_questions
    ADD CONSTRAINT material_questions_pkey PRIMARY KEY (question_id);


--
-- Name: material_quizzes material_quizzes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_quizzes
    ADD CONSTRAINT material_quizzes_pkey PRIMARY KEY (quiz_id);


--
-- Name: material_study_note_analysis material_study_note_analysis_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_study_note_analysis
    ADD CONSTRAINT material_study_note_analysis_pkey PRIMARY KEY (id);


--
-- Name: material_summaries material_summaries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_summaries
    ADD CONSTRAINT material_summaries_pkey PRIMARY KEY (summary_id);


--
-- Name: materials materials_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.materials
    ADD CONSTRAINT materials_pkey PRIMARY KEY (material_id);


--
-- Name: mindmap_node_memo mindmap_node_memo_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mindmap_node_memo
    ADD CONSTRAINT mindmap_node_memo_pkey PRIMARY KEY (node_memo_id);


--
-- Name: plan_analysis_item plan_analysis_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_analysis_item
    ADD CONSTRAINT plan_analysis_item_pkey PRIMARY KEY (item_id);


--
-- Name: plan_analysis plan_analysis_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_analysis
    ADD CONSTRAINT plan_analysis_pkey PRIMARY KEY (analysis_id);


--
-- Name: planner_ai_result planner_ai_result_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planner_ai_result
    ADD CONSTRAINT planner_ai_result_pkey PRIMARY KEY (id);


--
-- Name: planners planners_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planners
    ADD CONSTRAINT planners_pkey PRIMARY KEY (planner_id);


--
-- Name: refresh_tokens refresh_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.refresh_tokens
    ADD CONSTRAINT refresh_tokens_pkey PRIMARY KEY (token_id);


--
-- Name: reports reports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reports
    ADD CONSTRAINT reports_pkey PRIMARY KEY (report_id);


--
-- Name: review_notes review_notes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_notes
    ADD CONSTRAINT review_notes_pkey PRIMARY KEY (review_note_id);


--
-- Name: roadmap_steps roadmap_steps_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roadmap_steps
    ADD CONSTRAINT roadmap_steps_pkey PRIMARY KEY (step_id);


--
-- Name: roadmap_tasks roadmap_tasks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roadmap_tasks
    ADD CONSTRAINT roadmap_tasks_pkey PRIMARY KEY (task_id);


--
-- Name: roadmaps roadmaps_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roadmaps
    ADD CONSTRAINT roadmaps_pkey PRIMARY KEY (roadmap_id);


--
-- Name: socratic_review_sessions socratic_review_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.socratic_review_sessions
    ADD CONSTRAINT socratic_review_sessions_pkey PRIMARY KEY (id);


--
-- Name: study_journals study_journals_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.study_journals
    ADD CONSTRAINT study_journals_pkey PRIMARY KEY (id);


--
-- Name: timers timers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.timers
    ADD CONSTRAINT timers_pkey PRIMARY KEY (id);


--
-- Name: todos todos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.todos
    ADD CONSTRAINT todos_pkey PRIMARY KEY (todo_id);


--
-- Name: group_study_members uk20d84si0xghfghyc4s4v247x1; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_members
    ADD CONSTRAINT uk20d84si0xghfghyc4s4v247x1 UNIQUE (group_study_id, user_id);


--
-- Name: blog_likes uk2r7s5nedkxr29ray23enf1e2; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blog_likes
    ADD CONSTRAINT uk2r7s5nedkxr29ray23enf1e2 UNIQUE (blog_id, user_id);


--
-- Name: group_study_attendances uk6on9va8wemkcs5sa1xa99knxh; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_attendances
    ADD CONSTRAINT uk6on9va8wemkcs5sa1xa99knxh UNIQUE (group_study_id, user_id, attendance_date);


--
-- Name: users uk_6dotkott2kjsp8vw4d0m25fb7; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT uk_6dotkott2kjsp8vw4d0m25fb7 UNIQUE (email);


--
-- Name: planner_ai_result uk_afe1m9cqpgvyv8563mkq3k8bj; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planner_ai_result
    ADD CONSTRAINT uk_afe1m9cqpgvyv8563mkq3k8bj UNIQUE (planner_id);


--
-- Name: roadmaps uk_b6kspspapnmtp17lb366jyepv; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roadmaps
    ADD CONSTRAINT uk_b6kspspapnmtp17lb366jyepv UNIQUE (material_id);


--
-- Name: material_memos uk_babt5xq5rt3k55m5vx8f8rivn; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_memos
    ADD CONSTRAINT uk_babt5xq5rt3k55m5vx8f8rivn UNIQUE (material_id);


--
-- Name: material_feedbacks uk_d51284d96aac0bu9tigun4e9y; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_feedbacks
    ADD CONSTRAINT uk_d51284d96aac0bu9tigun4e9y UNIQUE (material_id);


--
-- Name: material_summaries uk_fgesfdn6iholhxukb25ae62vl; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_summaries
    ADD CONSTRAINT uk_fgesfdn6iholhxukb25ae62vl UNIQUE (material_id);


--
-- Name: group_study_invitations uk_group_study_invitations_token; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_invitations
    ADD CONSTRAINT uk_group_study_invitations_token UNIQUE (token);


--
-- Name: refresh_tokens uk_jck5t12t1ydpkrtirmlveg5x; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.refresh_tokens
    ADD CONSTRAINT uk_jck5t12t1ydpkrtirmlveg5x UNIQUE (email);


--
-- Name: learning_recommendations uk_learning_rec_user_dedup; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.learning_recommendations
    ADD CONSTRAINT uk_learning_rec_user_dedup UNIQUE (user_id, dedup_key);


--
-- Name: material_group_shares uk_material_group_share; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_group_shares
    ADD CONSTRAINT uk_material_group_share UNIQUE (material_id, group_study_id);


--
-- Name: chat_messages uk_mi4cjd1brrbg8d6tp8yat557x; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.chat_messages
    ADD CONSTRAINT uk_mi4cjd1brrbg8d6tp8yat557x UNIQUE (event_id);


--
-- Name: mindmap_node_memo uk_mindmap_node_memo_user_material_node; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mindmap_node_memo
    ADD CONSTRAINT uk_mindmap_node_memo_user_material_node UNIQUE (user_id, material_id, node_id);


--
-- Name: socratic_review_sessions uk_socratic_session_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.socratic_review_sessions
    ADD CONSTRAINT uk_socratic_session_id UNIQUE (session_id);


--
-- Name: material_study_note_analysis uk_study_note_material; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_study_note_analysis
    ADD CONSTRAINT uk_study_note_material UNIQUE (material_id);


--
-- Name: group_study_quiz_session_answers ukjksel4jekwnt7y926je5c1wao; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quiz_session_answers
    ADD CONSTRAINT ukjksel4jekwnt7y926je5c1wao UNIQUE (session_id, user_id, question_id);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (user_id);


--
-- Name: document_chunk document_chunk_material_id_chunk_index_key; Type: CONSTRAINT; Schema: rag; Owner: -
--

ALTER TABLE ONLY rag.document_chunk
    ADD CONSTRAINT document_chunk_material_id_chunk_index_key UNIQUE (material_id, chunk_index);


--
-- Name: document_chunk document_chunk_pkey; Type: CONSTRAINT; Schema: rag; Owner: -
--

ALTER TABLE ONLY rag.document_chunk
    ADD CONSTRAINT document_chunk_pkey PRIMARY KEY (id);


--
-- Name: rag_query_log rag_query_log_pkey; Type: CONSTRAINT; Schema: rag; Owner: -
--

ALTER TABLE ONLY rag.rag_query_log
    ADD CONSTRAINT rag_query_log_pkey PRIMARY KEY (id);


--
-- Name: idx_agent_turn_session_id; Type: INDEX; Schema: ai; Owner: -
--

CREATE INDEX idx_agent_turn_session_id ON ai.agent_turn USING btree (session_id);


--
-- Name: idx_conv_msg_session_id; Type: INDEX; Schema: ai; Owner: -
--

CREATE INDEX idx_conv_msg_session_id ON ai.conversation_message USING btree (session_id);


--
-- Name: idx_conv_sess_material_id; Type: INDEX; Schema: ai; Owner: -
--

CREATE INDEX idx_conv_sess_material_id ON ai.conversation_session USING btree (material_id);


--
-- Name: idx_conv_sess_room_id; Type: INDEX; Schema: ai; Owner: -
--

CREATE INDEX idx_conv_sess_room_id ON ai.conversation_session USING btree (room_id);


--
-- Name: idx_conv_sess_user_id; Type: INDEX; Schema: ai; Owner: -
--

CREATE INDEX idx_conv_sess_user_id ON ai.conversation_session USING btree (user_id);


--
-- Name: idx_val_job_message_id; Type: INDEX; Schema: ai; Owner: -
--

CREATE INDEX idx_val_job_message_id ON ai.validation_job USING btree (message_id);


--
-- Name: idx_chat_messages_room_created; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_chat_messages_room_created ON public.chat_messages USING btree (agent_room_id, created_at);


--
-- Name: idx_group_study_invitations_group; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_group_study_invitations_group ON public.group_study_invitations USING btree (group_study_id);


--
-- Name: idx_learning_rec_user_material; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_learning_rec_user_material ON public.learning_recommendations USING btree (user_id, material_id);


--
-- Name: idx_learning_rec_user_planner; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_learning_rec_user_planner ON public.learning_recommendations USING btree (user_id, planner_id);


--
-- Name: idx_lle_user_created; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_lle_user_created ON public.learning_loop_events USING btree (user_id, created_at);


--
-- Name: idx_lle_user_material; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_lle_user_material ON public.learning_loop_events USING btree (user_id, material_id);


--
-- Name: idx_lle_user_source; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_lle_user_source ON public.learning_loop_events USING btree (user_id, source_type, source_id);


--
-- Name: idx_material_group_share_group; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_material_group_share_group ON public.material_group_shares USING btree (group_study_id);


--
-- Name: ix_gsq_sessions_group_created; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_gsq_sessions_group_created ON public.group_study_quiz_sessions USING btree (group_study_id, created_at);


--
-- Name: ix_timers_group_start; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_timers_group_start ON public.timers USING btree (group_study_id, start_time);


--
-- Name: ix_timers_user_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_timers_user_status ON public.timers USING btree (user_id, status);


--
-- Name: uk_todos_source_schedule; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uk_todos_source_schedule ON public.todos USING btree (user_id, source_type, source_id, schedule_date) WHERE (source_type IS NOT NULL);


--
-- Name: ux_timers_user_active; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_timers_user_active ON public.timers USING btree (user_id) WHERE ((status)::text = 'STARTED'::text);


--
-- Name: idx_document_chunk_content_hash; Type: INDEX; Schema: rag; Owner: -
--

CREATE INDEX idx_document_chunk_content_hash ON rag.document_chunk USING btree (content_hash);


--
-- Name: idx_document_chunk_material_id; Type: INDEX; Schema: rag; Owner: -
--

CREATE INDEX idx_document_chunk_material_id ON rag.document_chunk USING btree (material_id);


--
-- Name: idx_rag_document_chunk_embedding_hnsw; Type: INDEX; Schema: rag; Owner: -
--

CREATE INDEX idx_rag_document_chunk_embedding_hnsw ON rag.document_chunk USING hnsw (embedding public.vector_cosine_ops) WITH (m='16', ef_construction='64');


--
-- Name: idx_rag_query_log_material_id; Type: INDEX; Schema: rag; Owner: -
--

CREATE INDEX idx_rag_query_log_material_id ON rag.rag_query_log USING btree (material_id);


--
-- Name: idx_rag_query_log_session_id; Type: INDEX; Schema: rag; Owner: -
--

CREATE INDEX idx_rag_query_log_session_id ON rag.rag_query_log USING btree (session_id);


--
-- Name: idx_rag_query_log_user_id; Type: INDEX; Schema: rag; Owner: -
--

CREATE INDEX idx_rag_query_log_user_id ON rag.rag_query_log USING btree (user_id);


--
-- Name: conversation_message fk_message_session; Type: FK CONSTRAINT; Schema: ai; Owner: -
--

ALTER TABLE ONLY ai.conversation_message
    ADD CONSTRAINT fk_message_session FOREIGN KEY (session_id) REFERENCES ai.conversation_session(session_id) ON DELETE CASCADE;


--
-- Name: agent_turn fk_turn_session; Type: FK CONSTRAINT; Schema: ai; Owner: -
--

ALTER TABLE ONLY ai.agent_turn
    ADD CONSTRAINT fk_turn_session FOREIGN KEY (session_id) REFERENCES ai.conversation_session(session_id) ON DELETE CASCADE;


--
-- Name: validation_job fk_val_job_message; Type: FK CONSTRAINT; Schema: ai; Owner: -
--

ALTER TABLE ONLY ai.validation_job
    ADD CONSTRAINT fk_val_job_message FOREIGN KEY (message_id) REFERENCES ai.conversation_message(message_id) ON DELETE CASCADE;


--
-- Name: group_study_quizzes fk1ig4my0yl3yxcrt9xs1a84hyw; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quizzes
    ADD CONSTRAINT fk1ig4my0yl3yxcrt9xs1a84hyw FOREIGN KEY (group_study_id) REFERENCES public.group_studies(group_study_id);


--
-- Name: group_study_reports fk2cexamgi3g479bqd604tp3ft6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_reports
    ADD CONSTRAINT fk2cexamgi3g479bqd604tp3ft6 FOREIGN KEY (reporter_id) REFERENCES public.users(user_id);


--
-- Name: roadmap_tasks fk2mcyp8flin91lej7bkwjbtqax; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roadmap_tasks
    ADD CONSTRAINT fk2mcyp8flin91lej7bkwjbtqax FOREIGN KEY (step_id) REFERENCES public.roadmap_steps(step_id);


--
-- Name: group_study_quizzes fk2t7vmcfnpc9rwc6rtvyrp3ce6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quizzes
    ADD CONSTRAINT fk2t7vmcfnpc9rwc6rtvyrp3ce6 FOREIGN KEY (creator_id) REFERENCES public.users(user_id);


--
-- Name: group_study_quiz_questions fk43p5b5ui3h4e355ueygwpgxna; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quiz_questions
    ADD CONSTRAINT fk43p5b5ui3h4e355ueygwpgxna FOREIGN KEY (quiz_id) REFERENCES public.group_study_quizzes(group_study_quiz_id);


--
-- Name: material_questions fk62iam3rk5tttsu8tanmtydwqk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_questions
    ADD CONSTRAINT fk62iam3rk5tttsu8tanmtydwqk FOREIGN KEY (material_id) REFERENCES public.materials(material_id);


--
-- Name: group_study_quiz_sessions fk6hg767a9ko0p1cyecbc4r4sns; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quiz_sessions
    ADD CONSTRAINT fk6hg767a9ko0p1cyecbc4r4sns FOREIGN KEY (group_study_id) REFERENCES public.group_studies(group_study_id);


--
-- Name: group_study_attendances fk6hqh3uve7rs3fm1n4mfsscq1y; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_attendances
    ADD CONSTRAINT fk6hqh3uve7rs3fm1n4mfsscq1y FOREIGN KEY (group_study_id) REFERENCES public.group_studies(group_study_id);


--
-- Name: group_studies fk6kpltojwn2ccceyg84sulx1nt; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_studies
    ADD CONSTRAINT fk6kpltojwn2ccceyg84sulx1nt FOREIGN KEY (leader_id) REFERENCES public.users(user_id);


--
-- Name: group_study_materials fk8p5smx36q76fgg0f26nvqvslv; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_materials
    ADD CONSTRAINT fk8p5smx36q76fgg0f26nvqvslv FOREIGN KEY (group_study_id) REFERENCES public.group_studies(group_study_id);


--
-- Name: todos fk9605g76a1dggbvs18f2r80gvu; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.todos
    ADD CONSTRAINT fk9605g76a1dggbvs18f2r80gvu FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: roadmap_steps fkaixih6wxle6otd96vgfj4u95d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roadmap_steps
    ADD CONSTRAINT fkaixih6wxle6otd96vgfj4u95d FOREIGN KEY (roadmap_id) REFERENCES public.roadmaps(roadmap_id);


--
-- Name: group_study_quiz_sessions fkav9xxmcjros555ikva434vn3f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quiz_sessions
    ADD CONSTRAINT fkav9xxmcjros555ikva434vn3f FOREIGN KEY (quiz_id) REFERENCES public.group_study_quizzes(group_study_quiz_id);


--
-- Name: chat_messages fkb0yjrnqjs46lxkousqxvde1l1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.chat_messages
    ADD CONSTRAINT fkb0yjrnqjs46lxkousqxvde1l1 FOREIGN KEY (agent_room_id) REFERENCES public.agent_chat_rooms(agent_room_id);


--
-- Name: reports fkb3bqi44mjskbnwupr31nfq5ui; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reports
    ADD CONSTRAINT fkb3bqi44mjskbnwupr31nfq5ui FOREIGN KEY (reported_user_id) REFERENCES public.users(user_id);


--
-- Name: group_study_reports fkb5y24bo40jieym14oqd6ipkkd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_reports
    ADD CONSTRAINT fkb5y24bo40jieym14oqd6ipkkd FOREIGN KEY (group_study_id) REFERENCES public.group_studies(group_study_id);


--
-- Name: blog_comments fkbovv268mg0vg57pkp0nb1bkq4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blog_comments
    ADD CONSTRAINT fkbovv268mg0vg57pkp0nb1bkq4 FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: roadmaps fkbpr3ob8r028d9i3ngdfy7he5m; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roadmaps
    ADD CONSTRAINT fkbpr3ob8r028d9i3ngdfy7he5m FOREIGN KEY (material_id) REFERENCES public.materials(material_id);


--
-- Name: group_study_join_applications fkbwjqaqvn0yjk0d7k9x36ns2qc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_join_applications
    ADD CONSTRAINT fkbwjqaqvn0yjk0d7k9x36ns2qc FOREIGN KEY (group_study_id) REFERENCES public.group_studies(group_study_id);


--
-- Name: reports fkd3qiw2om5d2oh5xb7fbdcq225; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reports
    ADD CONSTRAINT fkd3qiw2om5d2oh5xb7fbdcq225 FOREIGN KEY (reporter_id) REFERENCES public.users(user_id);


--
-- Name: group_study_invitations fkd51csmm542hcfhrxofxwuw1ej; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_invitations
    ADD CONSTRAINT fkd51csmm542hcfhrxofxwuw1ej FOREIGN KEY (created_by) REFERENCES public.users(user_id);


--
-- Name: group_study_join_applications fkdq4eilu1lsebaa0pb6qj9op8x; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_join_applications
    ADD CONSTRAINT fkdq4eilu1lsebaa0pb6qj9op8x FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: material_summaries fkev7d2gud3wqa05heb4s5nf9rw; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_summaries
    ADD CONSTRAINT fkev7d2gud3wqa05heb4s5nf9rw FOREIGN KEY (material_id) REFERENCES public.materials(material_id);


--
-- Name: inquiries fkfks94q8sobcuibrudbr3im380; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inquiries
    ADD CONSTRAINT fkfks94q8sobcuibrudbr3im380 FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: blog_likes fkfqaey79qg6v969ymdp40ft3b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blog_likes
    ADD CONSTRAINT fkfqaey79qg6v969ymdp40ft3b FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: agents fkghfyl0p8hu75su0shy2peuup0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agents
    ADD CONSTRAINT fkghfyl0p8hu75su0shy2peuup0 FOREIGN KEY (agent_room_id) REFERENCES public.agent_chat_rooms(agent_room_id);


--
-- Name: group_study_quiz_session_answers fki94e0i60gcmmxgk6l42gvg0y0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_quiz_session_answers
    ADD CONSTRAINT fki94e0i60gcmmxgk6l42gvg0y0 FOREIGN KEY (session_id) REFERENCES public.group_study_quiz_sessions(group_study_quiz_session_id);


--
-- Name: material_feedbacks fkjurr4a8jt4xp481quh7e381km; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_feedbacks
    ADD CONSTRAINT fkjurr4a8jt4xp481quh7e381km FOREIGN KEY (material_id) REFERENCES public.materials(material_id);


--
-- Name: chat_messages fkmb901ihglw9xrlbi57uahr835; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.chat_messages
    ADD CONSTRAINT fkmb901ihglw9xrlbi57uahr835 FOREIGN KEY (agent_id) REFERENCES public.agents(agent_id);


--
-- Name: blog_comments fknadbu7mnnulxvib0jc5dqn7to; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blog_comments
    ADD CONSTRAINT fknadbu7mnnulxvib0jc5dqn7to FOREIGN KEY (blog_id) REFERENCES public.blogs(blog_id);


--
-- Name: group_chat_messages fknelf2uxn3hs6kwu2k6wyivh6r; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_chat_messages
    ADD CONSTRAINT fknelf2uxn3hs6kwu2k6wyivh6r FOREIGN KEY (group_study_id) REFERENCES public.group_studies(group_study_id);


--
-- Name: group_study_invitations fkngo3m55ca8c7t4o9udmcl0qqh; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_invitations
    ADD CONSTRAINT fkngo3m55ca8c7t4o9udmcl0qqh FOREIGN KEY (group_study_id) REFERENCES public.group_studies(group_study_id);


--
-- Name: material_quizzes fko0a0swe2pg5sb6k0xciing6ve; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_quizzes
    ADD CONSTRAINT fko0a0swe2pg5sb6k0xciing6ve FOREIGN KEY (material_id) REFERENCES public.materials(material_id);


--
-- Name: blog_likes fkojo8uaqhkmbtqa8duxtbq56w3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blog_likes
    ADD CONSTRAINT fkojo8uaqhkmbtqa8duxtbq56w3 FOREIGN KEY (blog_id) REFERENCES public.blogs(blog_id);


--
-- Name: material_memos fkp87lwtgkthk4naredkvtaj6io; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.material_memos
    ADD CONSTRAINT fkp87lwtgkthk4naredkvtaj6io FOREIGN KEY (material_id) REFERENCES public.materials(material_id);


--
-- Name: group_study_materials fkpf7i77j2vovpaunvktnoke0qv; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_materials
    ADD CONSTRAINT fkpf7i77j2vovpaunvktnoke0qv FOREIGN KEY (uploader_id) REFERENCES public.users(user_id);


--
-- Name: blogs fkpg4damav6db6a6fh5peylcni5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.blogs
    ADD CONSTRAINT fkpg4damav6db6a6fh5peylcni5 FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: group_study_members fkqoahggs6dr2x7m35ml23e4h1g; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_members
    ADD CONSTRAINT fkqoahggs6dr2x7m35ml23e4h1g FOREIGN KEY (group_study_id) REFERENCES public.group_studies(group_study_id);


--
-- Name: group_study_attendances fkr87ix72mhu20jchvcst29gq5e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_attendances
    ADD CONSTRAINT fkr87ix72mhu20jchvcst29gq5e FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: agent_chat_rooms fkrc221ti0sjs2juq1qbgooc261; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_chat_rooms
    ADD CONSTRAINT fkrc221ti0sjs2juq1qbgooc261 FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: timers fkrf5savj0kgwv5a0o0rj9mm1vs; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.timers
    ADD CONSTRAINT fkrf5savj0kgwv5a0o0rj9mm1vs FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: group_study_reports fks96w1d2mq7ue2wgt9ofn00s5c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_reports
    ADD CONSTRAINT fks96w1d2mq7ue2wgt9ofn00s5c FOREIGN KEY (reported_user_id) REFERENCES public.users(user_id);


--
-- Name: group_study_members fkshns5uudpds4n6l9b92qpbveb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_study_members
    ADD CONSTRAINT fkshns5uudpds4n6l9b92qpbveb FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: reports fksx12mtrc4roys0fm21h7rfju6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reports
    ADD CONSTRAINT fksx12mtrc4roys0fm21h7rfju6 FOREIGN KEY (reported_comment_id) REFERENCES public.blog_comments(comment_id);


--
-- Name: reports fkyoqkpm5mvj9k73efguqwgewu; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reports
    ADD CONSTRAINT fkyoqkpm5mvj9k73efguqwgewu FOREIGN KEY (reported_blog_id) REFERENCES public.blogs(blog_id);


--
-- PostgreSQL database dump complete
--

RESET ROLE;
