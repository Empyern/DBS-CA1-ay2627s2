-- ============================================
-- CREATE DATABASE (run separately in psql)
-- ============================================
-- CREATE DATABASE ecommerce;

-- ============================================
-- DROP EXISTING TABLES (for clean setup)
-- ============================================

DROP TABLE IF EXISTS public.sale_order_item CASCADE;
DROP TABLE IF EXISTS public.sale_order CASCADE;
DROP TABLE IF EXISTS public.comment CASCADE;
DROP TABLE IF EXISTS public.member CASCADE;
DROP TABLE IF EXISTS public.member_role CASCADE;
DROP TABLE IF EXISTS public.product CASCADE;
DROP TABLE IF EXISTS public.review CASCADE;

-- ============================================
-- CREATE TABLES (Pre-existing schema)
-- ============================================

CREATE TABLE public.member_role (
    id SERIAL PRIMARY KEY,
    name CHARACTER VARYING(25)
);

CREATE TABLE public.member (
    id SERIAL PRIMARY KEY,
    username CHARACTER VARYING(50) NOT NULL UNIQUE,
    email CHARACTER VARYING(50) NOT NULL UNIQUE,
    dob DATE NOT NULL,
    password CHARACTER VARYING(255) NOT NULL,
    role INTEGER NOT NULL,
    gender CHARACTER(1) NOT NULL,
    CONSTRAINT fk_member_role_id FOREIGN KEY (role) REFERENCES public.member_role(id)
);

CREATE TABLE public.product (
    id SERIAL PRIMARY KEY,
    name CHARACTER VARYING(255),
    description TEXT,
    unit_price NUMERIC NOT NULL,
    stock_quantity NUMERIC DEFAULT 0 NOT NULL,
    country CHARACTER VARYING(100),
    product_type CHARACTER VARYING(50),
    image_url CHARACTER VARYING(255) DEFAULT '/images/product.png',
    manufactured_on TIMESTAMP WITHOUT TIME ZONE
);

CREATE TABLE public.review (
    id SERIAL PRIMARY KEY,
    rating SMALLINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
    review_text TEXT NOT NULL CHECK (BTRIM(review_text) <> ''),
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP NOT NULL DEFAULT NOW(),
    member_id INT NOT NULL REFERENCES public.member(id),
    product_id INT NOT NULL REFERENCES public.product(id),
    UNIQUE (member_id, product_id)
);

CREATE TABLE public.comment (
    product_id INT NOT NULL REFERENCES public.product(id),
    comment_id INT NOT NULL,
    review_id INT NOT NULL,
    member_id INT NOT NULL REFERENCES public.member(id),
    parent_comment_id INT,
    comment TEXT CHECK (comment IS NULL OR BTRIM(comment) <> ''),
    created_at TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP NOT NULL DEFAULT NOW(),

    PRIMARY KEY (product_id, comment_id),
    UNIQUE (product_id, review_id, comment_id),

    FOREIGN KEY (review_id)
        REFERENCES public.review(id)
        ON DELETE CASCADE,
    -- FK checks if a row that matches all three fields exist. 
    --  ON DELETE shouldn't be necessary since there should be no delete operations happening on comment unless 
    -- the review is deleted but that is what the above FK is for.
    FOREIGN KEY (product_id, review_id, parent_comment_id)
        REFERENCES public.comment(product_id, review_id, comment_id)
        ON DELETE SET NULL
);

CREATE TABLE public.sale_order (
    id SERIAL PRIMARY KEY,
    member_id INTEGER,
    order_datetime TIMESTAMP WITHOUT TIME ZONE NOT NULL,
    status CHARACTER VARYING(10),
    CONSTRAINT fk_sale_order_member FOREIGN KEY (member_id) REFERENCES public.member(id)
);

CREATE TABLE public.sale_order_item (
    id SERIAL PRIMARY KEY,
    sale_order_id INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    quantity NUMERIC NOT NULL,
    CONSTRAINT fk_sale_order_item_sale_order FOREIGN KEY (sale_order_id) REFERENCES public.sale_order(id),
    CONSTRAINT fk_sale_order_item_product FOREIGN KEY (product_id) REFERENCES public.product(id)
);

-- Helper Functions
-- Application SQLSTATE contract:
-- 22023 = invalid argument/input
-- P0002 = resource not found
-- 42501 = operation forbidden
-- 23505 = duplicate/conflict

DROP FUNCTION IF EXISTS validate_required_id(INT, TEXT);
DROP FUNCTION IF EXISTS validate_positive_id(INT, TEXT);
DROP FUNCTION IF EXISTS validate_required_text(TEXT, TEXT);
DROP FUNCTION IF EXISTS validate_rating(SMALLINT);
DROP FUNCTION IF EXISTS validate_completed_purchase(INT, INT, TEXT);
DROP FUNCTION IF EXISTS validate_product_exists(INT);

CREATE OR REPLACE FUNCTION validate_required_id(p_id INT, p_error_message TEXT)
RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = p_error_message;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION validate_positive_id(p_id INT, p_error_message TEXT)
RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_id IS NULL OR p_id <= 0 THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = p_error_message;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION validate_required_text(p_text TEXT, p_error_message TEXT)
RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_text IS NULL OR BTRIM(p_text) = '' THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = p_error_message;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION validate_rating(p_rating SMALLINT)
RETURNS VOID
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

CREATE OR REPLACE FUNCTION validate_completed_purchase(
    p_member_id INT,
    p_product_id INT,
    p_error_message TEXT
)
RETURNS VOID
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

CREATE OR REPLACE FUNCTION validate_product_exists(p_product_id INT)
RETURNS VOID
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

DROP FUNCTION IF EXISTS validate_review_update_access(INT, INT);

CREATE OR REPLACE FUNCTION validate_review_update_access(p_member_id INT, p_review_id INT)
RETURNS VOID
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

-- Review Methods

DROP PROCEDURE IF EXISTS create_review(INT, INT, SMALLINT, TEXT);

CREATE OR REPLACE PROCEDURE create_review(
    IN p_member_id INT,
    IN p_product_id INT,
    IN p_rating SMALLINT,
    IN p_review TEXT,
    OUT p_message TEXT
)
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

DROP FUNCTION IF EXISTS get_reviews(INT);

CREATE FUNCTION get_reviews(IN p_member_id INT)
RETURNS TABLE(
    id INT,
    product_id INT,
    product_name VARCHAR,
    member_username VARCHAR,
    rating SMALLINT,
    review_text TEXT,
    created_at TIMESTAMP,
    updated_at TIMESTAMP
)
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

DROP PROCEDURE IF EXISTS update_review(INT, INT, SMALLINT, TEXT);

CREATE OR REPLACE PROCEDURE update_review(
    IN p_member_id INT,
    IN p_review_id INT,
    IN p_rating SMALLINT,
    IN p_review TEXT,
    OUT p_message TEXT
)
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

DROP PROCEDURE IF EXISTS delete_review(INT, INT);

CREATE OR REPLACE PROCEDURE delete_review(
    IN p_member_id INT,
    IN p_review_id INT,
    OUT p_message TEXT
)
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

-- Comment Methods

DROP PROCEDURE IF EXISTS create_comment(INT, INT, INT, INT, TEXT);

CREATE OR REPLACE PROCEDURE create_comment(
    IN p_member_id INT,
    IN p_product_id INT,
    IN p_review_id INT,
    IN p_parent_comment_id INT,
    IN p_comment_message TEXT,
    OUT p_message TEXT
)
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

DROP PROCEDURE IF EXISTS delete_comment(INT, INT, INT);

CREATE OR REPLACE PROCEDURE delete_comment(
    IN p_member_id INT,
    IN p_product_id INT,
    IN p_comment_id INT,
    OUT p_message TEXT
)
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

DROP FUNCTION IF EXISTS get_products();
DROP FUNCTION IF EXISTS get_product_by_id(INT);
DROP FUNCTION IF EXISTS get_product_reviews(INT);
DROP FUNCTION IF EXISTS get_comments(INT);

CREATE FUNCTION get_products()
RETURNS SETOF public.product
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT p.*
    FROM public.product p
    ORDER BY p.id;
END;
$$;

CREATE FUNCTION get_product_by_id(IN p_product_id INT)
RETURNS TABLE(
    id INT,
    name VARCHAR,
    description TEXT,
    unit_price NUMERIC,
    stock_quantity NUMERIC,
    country VARCHAR,
    product_type VARCHAR,
    image_url VARCHAR,
    manufactured_on TIMESTAMP
)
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

CREATE FUNCTION get_product_reviews(IN p_product_id INT)
RETURNS TABLE(
    review_id INT,
    member_id INT,
    member_username VARCHAR,
    rating SMALLINT,
    review_text TEXT,
    created_at TIMESTAMP,
    updated_at TIMESTAMP
)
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

CREATE FUNCTION get_comments(IN p_review_id INT)
RETURNS TABLE(
    comment_id INT,
    parent_comment_id INT,
    member_id INT,
    member_username VARCHAR,
    comment TEXT,
    created_at TIMESTAMP,
    updated_at TIMESTAMP
)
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

DROP FUNCTION IF EXISTS public.get_sale_order_summary(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT);
CREATE OR REPLACE FUNCTION get_sale_order_summary(
    p_start_date TEXT DEFAULT NULL,
    p_end_date TEXT DEFAULT NULL,
    p_product_type TEXT DEFAULT NULL,
    p_gender TEXT DEFAULT NULL,
    p_status TEXT DEFAULT NULL,
    p_sort_by TEXT DEFAULT 'order_date'
)
RETURNS TABLE (
    order_id INTEGER,
    order_datetime TIMESTAMP WITHOUT TIME ZONE,
    customer_name CHARACTER VARYING,
    gender CHARACTER(1),
    product_name CHARACTER VARYING,
    product_type CHARACTER VARYING,
    quantity NUMERIC,
    unit_price NUMERIC,
    total_amount NUMERIC,
    status CHARACTER VARYING,
    total_orders INTEGER,
    total_revenue NUMERIC,
    total_customers INTEGER,
    average_order_value NUMERIC
)
LANGUAGE PLPGSQL
STABLE
AS $$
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
$$;
