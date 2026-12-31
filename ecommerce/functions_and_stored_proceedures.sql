--
-- PostgreSQL database dump
--

\restrict OkVsyWYnBdeC1gqcUuv1pGzpmSh67oIOSJ9rbaWUAdD6D44ayc1jMBUPTIAZzaA

-- Dumped from database version 18.7
-- Dumped by pg_dump version 18.7

-- Started on 2026-12-31 17:40:56

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- TOC entry 254 (class 1255 OID 109702)
-- Name: create_comment(integer, integer, integer, integer, text); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.create_comment(IN p_member_id integer, IN p_product_id integer, IN p_review_id integer, IN p_parent_comment_id integer, IN p_comment_message text, OUT p_message text)
    LANGUAGE plpgsql
    AS $$
DECLARE
    current_comment_id INT;
    review_member_id INT;
    parent_member_id INT;
BEGIN
    PERFORM validate_positive_id(p_member_id, 'Member ID is required.');
    PERFORM validate_positive_id(p_product_id, 'Product ID is required.');
    PERFORM validate_positive_id(p_review_id, 'Review ID is required.');
    PERFORM validate_required_text(p_comment_message, 'Comment message is required.');

    IF p_parent_comment_id IS NOT NULL THEN
        PERFORM validate_positive_id(p_parent_comment_id, 'Parent comment ID must be positive.');
    END IF;

    -- Check whether review belongs to this product
    IF NOT EXISTS (
        SELECT 1
        FROM public.review
        WHERE id = p_review_id
          AND product_id = p_product_id
    ) THEN
        RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'The review does not belong to this product.';
    END IF;

    SELECT member_id
    INTO review_member_id
    FROM public.review
    WHERE id = p_review_id
      AND product_id = p_product_id;

    IF p_parent_comment_id IS NULL
       AND p_member_id = review_member_id THEN
        RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'The review author cannot post a top-level comment on their own review.';
    END IF;

    -- Lock product row
    PERFORM 1
    FROM public.product
    WHERE id = p_product_id
    FOR UPDATE;

    -- Check whether parent comment exists
    IF p_parent_comment_id IS NOT NULL THEN
        IF NOT EXISTS (
            SELECT 1
            FROM public.comment
            WHERE product_id = p_product_id
              AND comment_id = p_parent_comment_id
              AND review_id = p_review_id
        ) THEN
            RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'The parent comment does not exist for this review.';
        END IF;

        SELECT member_id
        INTO parent_member_id
        FROM public.comment
        WHERE product_id = p_product_id
          AND comment_id = p_parent_comment_id
          AND review_id = p_review_id;

        IF p_member_id = review_member_id
           AND p_member_id = parent_member_id THEN
            RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'The review author can only reply to comments made by other members.';
        END IF;
    END IF;

    -- Generate next comment ID
    SELECT COALESCE(MAX(comment_id), 0) + 1
    INTO current_comment_id
    FROM public.comment
    WHERE product_id = p_product_id;

    -- Insert comment
    INSERT INTO public.comment (
        member_id,
        product_id,
        comment_id,
        review_id,
        parent_comment_id,
        comment
    )
    VALUES (
        p_member_id,
        p_product_id,
        current_comment_id,
        p_review_id,
        p_parent_comment_id,
        BTRIM(p_comment_message)
    );

    p_message := 'Comment successfully posted';
END;
$$;


--
-- TOC entry 250 (class 1255 OID 109698)
-- Name: create_review(integer, integer, smallint, text); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.create_review(IN p_member_id integer, IN p_product_id integer, IN p_rating smallint, IN p_review text, OUT p_message text)
    LANGUAGE plpgsql
    AS $$
BEGIN
    PERFORM validate_positive_id(p_member_id, 'Member ID is required.');
    PERFORM validate_positive_id(p_product_id, 'Product ID is required.');
    PERFORM validate_required_text(p_review, 'Review text is required.');
    PERFORM validate_rating(p_rating);
    PERFORM validate_completed_purchase(
        p_member_id,
        p_product_id,
        'You must purchase this product and complete the order before reviewing it.'
    );

    -- Prevent duplicate reviews
    IF EXISTS (
        SELECT 1
        FROM public.review
        WHERE member_id = p_member_id
          AND product_id = p_product_id
    ) THEN
        RAISE EXCEPTION USING ERRCODE = '23505', MESSAGE = 'You have already reviewed this product.';
    END IF;

    INSERT INTO public.review (
        member_id,
        product_id,
        rating,
        review_text
    )
    VALUES (
        p_member_id,
        p_product_id,
        p_rating,
        BTRIM(p_review)
    );

    p_message := 'Review created successfully';
END;
$$;


--
-- TOC entry 255 (class 1255 OID 109703)
-- Name: delete_comment(integer, integer, integer); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.delete_comment(IN p_member_id integer, IN p_product_id integer, IN p_comment_id integer, OUT p_message text)
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_comment TEXT;
BEGIN
    PERFORM validate_positive_id(p_member_id, 'Member ID is required.');
    PERFORM validate_positive_id(p_product_id, 'Product ID is required.');
    PERFORM validate_positive_id(p_comment_id, 'Comment ID is required.');

    IF NOT EXISTS (
        SELECT 1
        FROM public.comment
        WHERE product_id = p_product_id
          AND comment_id = p_comment_id
    ) THEN
        RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'Comment not found.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.comment
        WHERE product_id = p_product_id
          AND comment_id = p_comment_id
          AND member_id = p_member_id
    ) THEN
        RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'You can only delete comments that you posted.';
    END IF;

    SELECT comment
    INTO v_comment
    FROM public.comment
    WHERE product_id = p_product_id
      AND comment_id = p_comment_id
      AND member_id = p_member_id;

    IF v_comment IS NULL THEN
        RAISE EXCEPTION USING ERRCODE = '23505', MESSAGE = 'Comment has already been deleted.';
    END IF;

    UPDATE public.comment
    SET
        comment = NULL,
        updated_at = NOW()
    WHERE product_id = p_product_id
      AND comment_id = p_comment_id;

    p_message := 'Comment successfully deleted';
END;
$$;


--
-- TOC entry 253 (class 1255 OID 109701)
-- Name: delete_review(integer, integer); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.delete_review(IN p_member_id integer, IN p_review_id integer, OUT p_message text)
    LANGUAGE plpgsql
    AS $$
BEGIN
    PERFORM validate_positive_id(p_member_id, 'Member ID is required.');
    PERFORM validate_positive_id(p_review_id, 'Review ID is required.');

    IF NOT EXISTS (
        SELECT 1
        FROM public.review
        WHERE id = p_review_id
    ) THEN
        RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'Review not found.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.review
        WHERE id = p_review_id
          AND member_id = p_member_id
    ) THEN
        RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'You cannot delete this review as you did not create it.';
    END IF;

    DELETE FROM public.review
    WHERE id = p_review_id
      AND member_id = p_member_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'Review not found.';
    END IF;

    p_message := 'Review successfully deleted';
END;
$$;


--
-- TOC entry 259 (class 1255 OID 109707)
-- Name: get_comments(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_comments(p_review_id integer) RETURNS TABLE(comment_id integer, parent_comment_id integer, member_id integer, member_username character varying, comment text, created_at timestamp without time zone, updated_at timestamp without time zone)
    LANGUAGE plpgsql
    AS $$
BEGIN
    PERFORM validate_positive_id(p_review_id, 'Review ID is required.');

    IF NOT EXISTS (
        SELECT 1
        FROM public.review
        WHERE id = p_review_id
    ) THEN
        RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'Review not found.';
    END IF;

    RETURN QUERY
    SELECT
        c.comment_id,
        c.parent_comment_id,
        c.member_id,
        m.username,
        c.comment,
        c.created_at,
        c.updated_at
    FROM public.comment c
    JOIN public.member m
        ON m.id = c.member_id
    WHERE c.review_id = p_review_id
    ORDER BY c.comment_id;
END;
$$;


--
-- TOC entry 257 (class 1255 OID 109705)
-- Name: get_product_by_id(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_product_by_id(p_product_id integer) RETURNS TABLE(id integer, name character varying, description text, unit_price numeric, stock_quantity numeric, country character varying, product_type character varying, image_url character varying, manufactured_on timestamp without time zone)
    LANGUAGE plpgsql
    AS $$
BEGIN
    PERFORM validate_positive_id(p_product_id, 'Product ID is required.');
    PERFORM validate_product_exists(p_product_id);

    RETURN QUERY
    SELECT
        p.id,
        p.name,
        p.description,
        p.unit_price,
        p.stock_quantity,
        p.country,
        p.product_type,
        p.image_url,
        p.manufactured_on
    FROM public.product p
    WHERE p.id = p_product_id;
END;
$$;


--
-- TOC entry 258 (class 1255 OID 109706)
-- Name: get_product_reviews(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_product_reviews(p_product_id integer) RETURNS TABLE(review_id integer, member_id integer, member_username character varying, rating smallint, review_text text, created_at timestamp without time zone, updated_at timestamp without time zone)
    LANGUAGE plpgsql
    AS $$
BEGIN
    PERFORM validate_positive_id(p_product_id, 'Product ID is required.');
    PERFORM validate_product_exists(p_product_id);

    RETURN QUERY
    SELECT
        r.id,
        m.id,
        m.username,
        r.rating,
        r.review_text,
        r.created_at,
        r.updated_at
    FROM public.review r
    JOIN public.member m
        ON m.id = r.member_id
    WHERE r.product_id = p_product_id
    ORDER BY r.updated_at DESC, r.id DESC;
END;
$$;


--
-- TOC entry 223 (class 1259 OID 109407)
-- Name: product; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.product (
    id integer NOT NULL,
    name character varying(255),
    description text,
    unit_price numeric NOT NULL,
    stock_quantity numeric DEFAULT 0 NOT NULL,
    country character varying(100),
    product_type character varying(50),
    image_url character varying(255) DEFAULT '/images/product.png'::character varying,
    manufactured_on timestamp without time zone
);


--
-- TOC entry 256 (class 1255 OID 109704)
-- Name: get_products(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_products() RETURNS SETOF public.product
    LANGUAGE plpgsql
    AS $$
BEGIN
    RETURN QUERY
    SELECT p.*
    FROM public.product p
    ORDER BY p.id;
END;
$$;


--
-- TOC entry 251 (class 1255 OID 109699)
-- Name: get_reviews(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_reviews(p_member_id integer) RETURNS TABLE(id integer, product_id integer, product_name character varying, member_username character varying, rating smallint, review_text text, created_at timestamp without time zone, updated_at timestamp without time zone)
    LANGUAGE plpgsql
    AS $$
BEGIN
    PERFORM validate_positive_id(p_member_id, 'Member ID is required.');

    RETURN QUERY
    SELECT
        r.id,
        p.id,
        p.name,
        m.username,
        r.rating,
        r.review_text,
        r.created_at,
        r.updated_at
    FROM public.review r
    JOIN public.product p
        ON r.product_id = p.id
    JOIN public.member m
        ON r.member_id = m.id
    WHERE r.member_id = p_member_id
    ORDER BY r.updated_at DESC, r.id DESC;
END;
$$;


--
-- TOC entry 260 (class 1255 OID 109708)
-- Name: get_sale_order_summary(text, text, text, text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_sale_order_summary(p_start_date text DEFAULT NULL::text, p_end_date text DEFAULT NULL::text, p_product_type text DEFAULT NULL::text, p_gender text DEFAULT NULL::text, p_status text DEFAULT NULL::text, p_sort_by text DEFAULT 'order_date'::text) RETURNS TABLE(order_id integer, order_datetime timestamp without time zone, customer_name character varying, gender character, product_name character varying, product_type character varying, quantity numeric, unit_price numeric, total_amount numeric, status character varying, total_orders integer, total_revenue numeric, total_customers integer, average_order_value numeric)
    LANGUAGE plpgsql STABLE
    AS $_$
DECLARE
    v_start_date DATE;
    v_end_date DATE;
    v_start_date_text TEXT := NULLIF(BTRIM(p_start_date), '');
    v_end_date_text TEXT := NULLIF(BTRIM(p_end_date), '');
    v_product_type TEXT := NULLIF(BTRIM(p_product_type), '');
    v_gender TEXT := NULLIF(BTRIM(p_gender), '');
    v_status TEXT := NULLIF(BTRIM(p_status), '');
    v_sort_by TEXT := COALESCE(NULLIF(BTRIM(p_sort_by), ''), 'order_date');
BEGIN
    IF v_start_date_text IS NOT NULL THEN
        IF v_start_date_text !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN
            RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Start date must be a valid YYYY-MM-DD date.';
        END IF;
        BEGIN
            v_start_date := v_start_date_text::DATE;
        EXCEPTION
            WHEN invalid_datetime_format OR datetime_field_overflow THEN
                RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Start date must be a valid YYYY-MM-DD date.';
        END;
    END IF;

    IF v_end_date_text IS NOT NULL THEN
        IF v_end_date_text !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN
            RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'End date must be a valid YYYY-MM-DD date.';
        END IF;
        BEGIN
            v_end_date := v_end_date_text::DATE;
        EXCEPTION
            WHEN invalid_datetime_format OR datetime_field_overflow THEN
                RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'End date must be a valid YYYY-MM-DD date.';
        END;
    END IF;

    IF v_start_date IS NOT NULL AND v_end_date IS NOT NULL
       AND v_start_date > v_end_date THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Start date cannot be after end date.';
    END IF;

    IF v_product_type IS NOT NULL AND v_product_type NOT IN (
        'Classic Bottle', 'Insulated Bottle', 'Sports Bottle', 'Tumbler',
        'Kids Bottle', 'Infuser Bottle', 'Flask', 'Travel Bottle',
        'Filtered Bottle', 'Corporate Gift', 'Premium Bottle', 'Tea Bottle',
        'Eco Bottle'
    ) THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Invalid product category.';
    END IF;

    IF v_gender IS NOT NULL AND v_gender NOT IN ('M', 'F') THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Invalid gender filter.';
    END IF;

    IF v_status IS NOT NULL AND v_status NOT IN ('COMPLETED', 'PACKING', 'CANCELLED') THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Invalid order status filter.';
    END IF;

    IF v_sort_by NOT IN ('order_date', 'total_amount', 'customer_name', 'status') THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Invalid sort option.';
    END IF;

    RETURN QUERY
    WITH filtered_data AS (
        SELECT
            so.id AS order_id,
            so.order_datetime,
            m.username AS customer_name,
            m.gender,
            p.name AS product_name,
            p.product_type,
            soi.quantity,
            p.unit_price,
            soi.quantity * p.unit_price AS total_amount,
            so.status
        FROM public.sale_order so
        JOIN public.member m ON m.id = so.member_id
        JOIN public.sale_order_item soi ON soi.sale_order_id = so.id
        JOIN public.product p ON p.id = soi.product_id
        WHERE (v_start_date IS NULL OR so.order_datetime::DATE >= v_start_date)
          AND (v_end_date IS NULL OR so.order_datetime::DATE <= v_end_date)
          AND (v_product_type IS NULL OR p.product_type = v_product_type)
          AND (v_gender IS NULL OR m.gender::TEXT = v_gender)
          AND (v_status IS NULL OR so.status = v_status)
    ),
    order_totals AS (
        SELECT
            fd.order_id,
            MAX(fd.status) AS status,
            SUM(fd.total_amount) AS order_amount
        FROM filtered_data fd
        GROUP BY fd.order_id
    ),
    summary_stats AS (
        SELECT
            (SELECT COUNT(DISTINCT fd.order_id)
             FROM filtered_data fd)::INTEGER AS total_orders,
            (SELECT COUNT(DISTINCT fd.customer_name)
             FROM filtered_data fd)::INTEGER AS total_customers,
            COALESCE(
                (SELECT SUM(ot.order_amount)
                 FROM order_totals ot
                 WHERE ot.status = 'COMPLETED'),
                0
            )::NUMERIC AS total_revenue,
            CASE
                WHEN (SELECT COUNT(*) FROM order_totals ot
                      WHERE ot.status = 'COMPLETED') = 0 THEN 0::NUMERIC
                ELSE COALESCE(
                    (SELECT SUM(ot.order_amount)
                     FROM order_totals ot
                     WHERE ot.status = 'COMPLETED')
                    / (SELECT COUNT(*)
                       FROM order_totals ot
                       WHERE ot.status = 'COMPLETED'),
                    0
                )
            END AS average_order_value
        FROM (SELECT 1) AS base
    )
    SELECT
        fd.order_id,
        fd.order_datetime,
        fd.customer_name,
        fd.gender,
        fd.product_name,
        fd.product_type,
        fd.quantity,
        fd.unit_price,
        fd.total_amount,
        fd.status,
        ss.total_orders,
        ss.total_revenue,
        ss.total_customers,
        ss.average_order_value
    FROM filtered_data fd
    CROSS JOIN summary_stats ss
    ORDER BY
        CASE WHEN v_sort_by = 'total_amount' THEN fd.total_amount END DESC,
        CASE WHEN v_sort_by = 'customer_name' THEN fd.customer_name END ASC,
        CASE WHEN v_sort_by = 'status' THEN fd.status END ASC,
        CASE WHEN v_sort_by = 'order_date' THEN fd.order_datetime END DESC,
        fd.order_id DESC;
END;
$_$;


--
-- TOC entry 252 (class 1255 OID 109700)
-- Name: update_review(integer, integer, smallint, text); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.update_review(IN p_member_id integer, IN p_review_id integer, IN p_rating smallint, IN p_review text, OUT p_message text)
    LANGUAGE plpgsql
    AS $$
BEGIN
    PERFORM validate_positive_id(p_member_id, 'Member ID is required.');
    PERFORM validate_positive_id(p_review_id, 'Review ID is required.');
    PERFORM validate_required_text(p_review, 'Review text is required.');
    PERFORM validate_rating(p_rating);
    PERFORM validate_review_update_access(p_member_id, p_review_id);

    UPDATE public.review
    SET
        rating = p_rating,
        review_text = BTRIM(p_review),
        updated_at = NOW()
    WHERE member_id = p_member_id
      AND id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'Review not found, or you do not have permission to update it.';
    END IF;

    p_message := 'Review updated successfully';
END;
$$;


--
-- TOC entry 247 (class 1255 OID 109695)
-- Name: validate_completed_purchase(integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_completed_purchase(p_member_id integer, p_product_id integer, p_error_message text) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM public.sale_order so
        JOIN public.sale_order_item soi
            ON soi.sale_order_id = so.id
        WHERE so.member_id = p_member_id
          AND soi.product_id = p_product_id
          AND so.status = 'COMPLETED'
    ) THEN
        RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = p_error_message;
    END IF;
END;
$$;


--
-- TOC entry 233 (class 1255 OID 109692)
-- Name: validate_positive_id(integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_positive_id(p_id integer, p_error_message text) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF p_id IS NULL OR p_id <= 0 THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = p_error_message;
    END IF;
END;
$$;


--
-- TOC entry 248 (class 1255 OID 109696)
-- Name: validate_product_exists(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_product_exists(p_product_id integer) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM public.product
        WHERE id = p_product_id
    ) THEN
        RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'Product not found.';
    END IF;
END;
$$;


--
-- TOC entry 246 (class 1255 OID 109694)
-- Name: validate_rating(smallint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_rating(p_rating smallint) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF p_rating IS NULL THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Rating is required.';
    END IF;

    IF p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Rating must be between 1 and 5.';
    END IF;
END;
$$;


--
-- TOC entry 232 (class 1255 OID 109691)
-- Name: validate_required_id(integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_required_id(p_id integer, p_error_message text) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF p_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = p_error_message;
    END IF;
END;
$$;


--
-- TOC entry 245 (class 1255 OID 109693)
-- Name: validate_required_text(text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_required_text(p_text text, p_error_message text) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF p_text IS NULL OR BTRIM(p_text) = '' THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = p_error_message;
    END IF;
END;
$$;


--
-- TOC entry 249 (class 1255 OID 109697)
-- Name: validate_review_update_access(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_review_update_access(p_member_id integer, p_review_id integer) RETURNS void
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_product_id INT;
BEGIN
    SELECT product_id
    INTO v_product_id
    FROM public.review
    WHERE member_id = p_member_id
      AND id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'Review not found, or you do not have permission to update it.';
    END IF;

    PERFORM validate_completed_purchase(
        p_member_id,
        v_product_id,
        'You must purchase this product and complete the order before updating your review.'
    );
END;
$$;


--
-- TOC entry 231 (class 1259 OID 109576)
-- Name: comment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.comment (
    product_id integer NOT NULL,
    comment_id integer NOT NULL,
    review_id integer NOT NULL,
    member_id integer NOT NULL,
    parent_comment_id integer,
    comment text,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL,
    CONSTRAINT comment_comment_check CHECK (((comment IS NULL) OR (btrim(comment) <> ''::text)))
);


--
-- TOC entry 219 (class 1259 OID 109391)
-- Name: member; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member (
    id integer NOT NULL,
    username character varying(50) NOT NULL,
    email character varying(50) NOT NULL,
    dob date NOT NULL,
    password character varying(255) NOT NULL,
    role integer NOT NULL,
    gender character(1) NOT NULL
);


--
-- TOC entry 220 (class 1259 OID 109401)
-- Name: member_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5102 (class 0 OID 0)
-- Dependencies: 220
-- Name: member_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_id_seq OWNED BY public.member.id;


--
-- TOC entry 221 (class 1259 OID 109402)
-- Name: member_role; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member_role (
    id integer NOT NULL,
    name character varying(25)
);


--
-- TOC entry 222 (class 1259 OID 109406)
-- Name: member_role_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_role_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5103 (class 0 OID 0)
-- Dependencies: 222
-- Name: member_role_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_role_id_seq OWNED BY public.member_role.id;


--
-- TOC entry 224 (class 1259 OID 109417)
-- Name: product_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.product_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5104 (class 0 OID 0)
-- Dependencies: 224
-- Name: product_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.product_id_seq OWNED BY public.product.id;


--
-- TOC entry 230 (class 1259 OID 109545)
-- Name: review; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.review (
    id integer NOT NULL,
    rating smallint NOT NULL,
    review_text text NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL,
    member_id integer NOT NULL,
    product_id integer NOT NULL,
    CONSTRAINT review_rating_check CHECK (((rating >= 1) AND (rating <= 5))),
    CONSTRAINT review_review_text_check CHECK ((btrim(review_text) <> ''::text))
);


--
-- TOC entry 229 (class 1259 OID 109544)
-- Name: review_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.review_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5105 (class 0 OID 0)
-- Dependencies: 229
-- Name: review_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.review_id_seq OWNED BY public.review.id;


--
-- TOC entry 225 (class 1259 OID 109418)
-- Name: sale_order; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order (
    id integer NOT NULL,
    member_id integer,
    order_datetime timestamp without time zone NOT NULL,
    status character varying(10)
);


--
-- TOC entry 226 (class 1259 OID 109423)
-- Name: sale_order_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5106 (class 0 OID 0)
-- Dependencies: 226
-- Name: sale_order_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_id_seq OWNED BY public.sale_order.id;


--
-- TOC entry 227 (class 1259 OID 109424)
-- Name: sale_order_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order_item (
    id integer NOT NULL,
    sale_order_id integer NOT NULL,
    product_id integer NOT NULL,
    quantity numeric NOT NULL
);


--
-- TOC entry 228 (class 1259 OID 109433)
-- Name: sale_order_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_item_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5107 (class 0 OID 0)
-- Dependencies: 228
-- Name: sale_order_item_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_item_id_seq OWNED BY public.sale_order_item.id;


--
-- TOC entry 4903 (class 2604 OID 109434)
-- Name: member id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member ALTER COLUMN id SET DEFAULT nextval('public.member_id_seq'::regclass);


--
-- TOC entry 4904 (class 2604 OID 109435)
-- Name: member_role id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role ALTER COLUMN id SET DEFAULT nextval('public.member_role_id_seq'::regclass);


--
-- TOC entry 4905 (class 2604 OID 109436)
-- Name: product id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product ALTER COLUMN id SET DEFAULT nextval('public.product_id_seq'::regclass);


--
-- TOC entry 4910 (class 2604 OID 109548)
-- Name: review id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review ALTER COLUMN id SET DEFAULT nextval('public.review_id_seq'::regclass);


--
-- TOC entry 4908 (class 2604 OID 109437)
-- Name: sale_order id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order ALTER COLUMN id SET DEFAULT nextval('public.sale_order_id_seq'::regclass);


--
-- TOC entry 4909 (class 2604 OID 109438)
-- Name: sale_order_item id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item ALTER COLUMN id SET DEFAULT nextval('public.sale_order_item_id_seq'::regclass);


--
-- TOC entry 4937 (class 2606 OID 109591)
-- Name: comment comment_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_pkey PRIMARY KEY (product_id, comment_id);


--
-- TOC entry 4939 (class 2606 OID 109593)
-- Name: comment comment_product_id_review_id_comment_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_product_id_review_id_comment_id_key UNIQUE (product_id, review_id, comment_id);


--
-- TOC entry 4919 (class 2606 OID 109440)
-- Name: member member_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_email_key UNIQUE (email);


--
-- TOC entry 4921 (class 2606 OID 109442)
-- Name: member member_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_pkey PRIMARY KEY (id);


--
-- TOC entry 4925 (class 2606 OID 109444)
-- Name: member_role member_role_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role
    ADD CONSTRAINT member_role_pkey PRIMARY KEY (id);


--
-- TOC entry 4923 (class 2606 OID 109446)
-- Name: member member_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_username_key UNIQUE (username);


--
-- TOC entry 4927 (class 2606 OID 109448)
-- Name: product product_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product
    ADD CONSTRAINT product_pkey PRIMARY KEY (id);


--
-- TOC entry 4933 (class 2606 OID 109565)
-- Name: review review_member_id_product_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_member_id_product_id_key UNIQUE (member_id, product_id);


--
-- TOC entry 4935 (class 2606 OID 109563)
-- Name: review review_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_pkey PRIMARY KEY (id);


--
-- TOC entry 4931 (class 2606 OID 109450)
-- Name: sale_order_item sale_order_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT sale_order_item_pkey PRIMARY KEY (id);


--
-- TOC entry 4929 (class 2606 OID 109452)
-- Name: sale_order sale_order_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT sale_order_pkey PRIMARY KEY (id);


--
-- TOC entry 4946 (class 2606 OID 109599)
-- Name: comment comment_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- TOC entry 4947 (class 2606 OID 109594)
-- Name: comment comment_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.product(id);


--
-- TOC entry 4948 (class 2606 OID 109609)
-- Name: comment comment_product_id_review_id_parent_comment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_product_id_review_id_parent_comment_id_fkey FOREIGN KEY (product_id, review_id, parent_comment_id) REFERENCES public.comment(product_id, review_id, comment_id) ON DELETE SET NULL;


--
-- TOC entry 4949 (class 2606 OID 109604)
-- Name: comment comment_review_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_review_id_fkey FOREIGN KEY (review_id) REFERENCES public.review(id) ON DELETE CASCADE;


--
-- TOC entry 4940 (class 2606 OID 109453)
-- Name: member fk_member_role_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT fk_member_role_id FOREIGN KEY (role) REFERENCES public.member_role(id);


--
-- TOC entry 4942 (class 2606 OID 109458)
-- Name: sale_order_item fk_sale_order_item_product; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_product FOREIGN KEY (product_id) REFERENCES public.product(id);


--
-- TOC entry 4943 (class 2606 OID 109463)
-- Name: sale_order_item fk_sale_order_item_sale_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_sale_order FOREIGN KEY (sale_order_id) REFERENCES public.sale_order(id);


--
-- TOC entry 4941 (class 2606 OID 109468)
-- Name: sale_order fk_sale_order_member; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT fk_sale_order_member FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- TOC entry 4944 (class 2606 OID 109566)
-- Name: review review_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- TOC entry 4945 (class 2606 OID 109571)
-- Name: review review_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.product(id);


-- Completed on 2026-12-31 17:40:56

--
-- PostgreSQL database dump complete
--

\unrestrict OkVsyWYnBdeC1gqcUuv1pGzpmSh67oIOSJ9rbaWUAdD6D44ayc1jMBUPTIAZzaA

