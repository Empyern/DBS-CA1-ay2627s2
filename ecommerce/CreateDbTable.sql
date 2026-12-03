-- ============================================
-- CREATE DATABASE (run separately in psql)
-- ============================================
-- CREATE DATABASE ecommerce;

-- ============================================
-- DROP EXISTING TABLES (for clean setup)
-- ============================================

DROP TABLE IF EXISTS public.sale_order_item CASCADE;
DROP TABLE IF EXISTS public.sale_order CASCADE;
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

CREATE TABLE review(
	id SERIAL PRIMARY KEY,
	rating SMALLINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
	review_text TEXT NOT NULL,
	updated_at TIMESTAMP DEFAULT NOW(),
	member_id INT NOT NULL REFERENCES member(id),
    product_id INT NOT NULL REFERENCES product(id),
	UNIQUE (member_id, product_id)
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

DROP PROCEDURE IF EXISTS create_review(INT, INT, SMALLINT, TEXT);

CREATE PROCEDURE create_review(
    IN p_member_id INT,
    IN p_product_id INT,
    IN p_rating SMALLINT,
    IN p_review TEXT,
    OUT p_message TEXT
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_member_id IS NULL THEN
        RAISE EXCEPTION 'Member ID is required.';
    END IF;

    IF p_product_id IS NULL THEN
        RAISE EXCEPTION 'Product ID is required.';
    END IF;

    IF p_review IS NULL OR BTRIM(p_review) = '' THEN
        RAISE EXCEPTION 'Review text is required.';
    END IF;

    -- Validate rating
    IF p_rating IS NULL THEN
        RAISE EXCEPTION 'Rating is required.';
    END IF;

    IF p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be between 1 and 5.';
    END IF;

    -- Validate completed purchase
    IF NOT EXISTS (
        SELECT *
        FROM sale_order so
        JOIN sale_order_item soi
            ON soi.sale_order_id = so.id
        WHERE so.member_id = p_member_id
          AND soi.product_id = p_product_id
          AND so.status = 'COMPLETED'
    ) THEN
        RAISE EXCEPTION
            'You must purchase this product and complete the order before reviewing it.';
    END IF;

    -- Prevent duplicate reviews
    IF EXISTS (
        SELECT 1
        FROM review
        WHERE member_id = p_member_id
          AND product_id = p_product_id
    ) THEN
        RAISE EXCEPTION
            'You have already reviewed this product.';
    END IF;

    INSERT INTO review (
        member_id,
        product_id,
        rating,
        review_text
    )
    VALUES (
        p_member_id,
        p_product_id,
        p_rating,
        TRIM(p_review)
    );
    p_message := 'Rating created successfully';
END;
$$;

DROP FUNCTION IF EXISTS get_reviews;

CREATE FUNCTION get_reviews()
RETURNS TABLE(
	id INT,
	name VARCHAR,
	rating SMALLINT,
	review_text TEXT,
	updated_at TIMESTAMP
)
LANGUAGE plpgsql
AS $$
BEGIN 
	RETURN QUERY 
	SELECT 
		r.id, 
		p.name, 
		r.rating,
		r.review_text,
		r.updated_at 
		FROM review r
	JOIN product p on r.product_id = p.id;
END;
$$;

DROP PROCEDURE IF EXISTS update_review;

CREATE PROCEDURE update_review(
    IN p_member_id INT,
    IN p_product_id INT,
    IN p_rating SMALLINT,
    IN p_review TEXT,
    OUT p_message TEXT
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- Validate member ID
    IF p_member_id IS NULL THEN
        RAISE EXCEPTION 'Member ID is required.';
    END IF;

    -- Validate product ID
    IF p_product_id IS NULL THEN
        RAISE EXCEPTION 'Product ID is required.';
    END IF;

    -- Validate review text
    IF p_review IS NULL OR BTRIM(p_review) = '' THEN
        RAISE EXCEPTION 'Review text is required.';
    END IF;

    -- Validate rating
    IF p_rating IS NULL THEN
        RAISE EXCEPTION 'Rating is required.';
    END IF;

    IF p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be between 1 and 5.';
    END IF;

    -- Validate completed purchase
    IF NOT EXISTS (
        SELECT 1
        FROM sale_order so
        JOIN sale_order_item soi
            ON soi.sale_order_id = so.id
        WHERE so.member_id = p_member_id
          AND soi.product_id = p_product_id
          AND so.status = 'COMPLETED'
    ) THEN
        RAISE EXCEPTION
            'You must purchase this product and complete the order before updating your review.';
    END IF;

    -- Check whether review exists
    IF NOT EXISTS (
        SELECT 1
        FROM review
        WHERE member_id = p_member_id
          AND product_id = p_product_id
    ) THEN
        RAISE EXCEPTION
            'Review not found. You must create a review before updating it.';
    END IF;

    -- Update existing review
    UPDATE review
    SET
        rating = p_rating,
        review_text = TRIM(p_review)
    WHERE member_id = p_member_id
      AND product_id = p_product_id;

    p_message := 'Review updated successfully';

END;
$$;

DROP PROCEDURE IF EXISTS delete_review;

CREATE PROCEDURE delete_review(
    IN p_member_id INT,
    IN p_review_id INT,
    OUT p_message TEXT
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_member_id IS NULL THEN
        RAISE EXCEPTION 'Member ID is required.';
    END IF;

    IF p_review_id IS NULL THEN
        RAISE EXCEPTION 'Review ID is required.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM review
        WHERE id = p_review_id
          AND member_id = p_member_id
    ) THEN
        RAISE EXCEPTION
            'You cannot delete this review as you did not create it, or it does not exist.';
    END IF;

    DELETE FROM review
    WHERE id = p_review_id
      AND member_id = p_member_id;

    p_message := 'Review successfully deleted';

END;
$$;
