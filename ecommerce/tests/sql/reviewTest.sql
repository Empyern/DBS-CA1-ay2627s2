BEGIN;
DO $$
DECLARE
    v_role_id       INT;
    v_m1_id         INT;
    v_m2_id         INT;
    v_prod1_id      INT;
    v_prod2_id      INT;
    v_prod3_id      INT;
    v_so_completed  INT;
    v_so_packing    INT;
    v_so_cancelled  INT;
    v_so_recheck    INT;
    v_review_id     INT;
    v_review3_id    INT;
    v_comment_count INT;
    v_msg           TEXT;
    v_err           TEXT;
    v_sqlstate      TEXT;
    v_count         INT;
    v_saved_rating  SMALLINT;
    v_saved_text    TEXT;
BEGIN
    RAISE NOTICE '=== Setting up Review CRUD Unit Test Fixtures ===';

    INSERT INTO public.member_role (name) VALUES ('ut_review_user') RETURNING id INTO v_role_id;

    INSERT INTO public.member (username, email, dob, password, role, gender)
    VALUES ('ut_rev_m1', 'ut_rev_m1@example.com', '1995-01-01', 'pw', v_role_id, 'M')
    RETURNING id INTO v_m1_id;

    INSERT INTO public.member (username, email, dob, password, role, gender)
    VALUES ('ut_rev_m2', 'ut_rev_m2@example.com', '1996-02-02', 'pw', v_role_id, 'F')
    RETURNING id INTO v_m2_id;

    INSERT INTO public.product (name, unit_price, stock_quantity)
    VALUES ('UT Review Bottle 1', 20.00, 10) RETURNING id INTO v_prod1_id;

    INSERT INTO public.product (name, unit_price, stock_quantity)
    VALUES ('UT Review Bottle 2', 25.00, 10) RETURNING id INTO v_prod2_id;

    INSERT INTO public.product (name, unit_price, stock_quantity)
    VALUES ('UT Review Bottle 3', 30.00, 10) RETURNING id INTO v_prod3_id;

    -- Member 1: CANCELLED order + COMPLETED order for Product 1 (multiple orders allowed)
    INSERT INTO public.sale_order (member_id, order_datetime, status)
    VALUES (v_m1_id, NOW() - INTERVAL '3 days', 'CANCELLED') RETURNING id INTO v_so_cancelled;
    INSERT INTO public.sale_order_item (sale_order_id, product_id, quantity)
    VALUES (v_so_cancelled, v_prod1_id, 1);

    INSERT INTO public.sale_order (member_id, order_datetime, status)
    VALUES (v_m1_id, NOW() - INTERVAL '2 days', 'COMPLETED') RETURNING id INTO v_so_completed;
    INSERT INTO public.sale_order_item (sale_order_id, product_id, quantity)
    VALUES (v_so_completed, v_prod1_id, 2);

    -- Member 1: PACKING order for Product 2 (not completed yet)
    INSERT INTO public.sale_order (member_id, order_datetime, status)
    VALUES (v_m1_id, NOW() - INTERVAL '1 day', 'PACKING') RETURNING id INTO v_so_packing;
    INSERT INTO public.sale_order_item (sale_order_id, product_id, quantity)
    VALUES (v_so_packing, v_prod2_id, 1);

    -- Member 1: COMPLETED order for Product 3 (will later test update when status changes)
    INSERT INTO public.sale_order (member_id, order_datetime, status)
    VALUES (v_m1_id, NOW() - INTERVAL '1 day', 'COMPLETED') RETURNING id INTO v_so_recheck;
    INSERT INTO public.sale_order_item (sale_order_id, product_id, quantity)
    VALUES (v_so_recheck, v_prod3_id, 1);

    -- =========================================================
    -- 1. CREATE_REVIEW: SUCCESS CASES
    -- =========================================================

    -- Test 1: Valid review creation on completed purchase (with whitespace trimming)
    CALL create_review(v_m1_id, v_prod1_id, 5::SMALLINT, '   Excellent bottle!   ', v_msg);
    IF v_msg <> 'Review created successfully' THEN
        RAISE EXCEPTION 'Test 1 failed: unexpected message "%"', v_msg;
    END IF;

    SELECT id, rating, review_text
    INTO v_review_id, v_saved_rating, v_saved_text
    FROM public.review
    WHERE member_id = v_m1_id AND product_id = v_prod1_id;

    IF v_saved_rating <> 5 OR v_saved_text <> 'Excellent bottle!' THEN
        RAISE EXCEPTION 'Test 1 failed: saved rating=%, text="%"', v_saved_rating, v_saved_text;
    END IF;
    RAISE NOTICE 'PASS [Test 1 - Success]: Created review and trimmed review_text';

    -- Test 2: Valid minimum boundary rating (1) on Product 3
    CALL create_review(v_m1_id, v_prod3_id, 1::SMALLINT, 'Not great', v_msg);
    IF v_msg <> 'Review created successfully' THEN
        RAISE EXCEPTION 'Test 2 failed: unexpected message "%"', v_msg;
    END IF;
    RAISE NOTICE 'PASS [Test 2 - Success]: Created review with minimum rating = 1';

    -- =========================================================
    -- 2. CREATE_REVIEW: ERROR CASES
    -- =========================================================

    -- Test 3: Invalid member ID (NULL / <= 0)
    BEGIN
        CALL create_review(0, v_prod1_id, 5::SMALLINT, 'Good', v_msg);
        RAISE EXCEPTION 'Test 3 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Member ID is required.' THEN
            RAISE EXCEPTION 'Test 3 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 3 - Error]: Rejected non-positive member_id';

    -- Test 4: Invalid product ID (NULL)
    BEGIN
        CALL create_review(v_m1_id, NULL, 5::SMALLINT, 'Good', v_msg);
        RAISE EXCEPTION 'Test 4 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Product ID is required.' THEN
            RAISE EXCEPTION 'Test 4 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 4 - Error]: Rejected NULL product_id';

    -- Test 5: Blank review text
    BEGIN
        CALL create_review(v_m1_id, v_prod1_id, 5::SMALLINT, '   ', v_msg);
        RAISE EXCEPTION 'Test 5 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Review text is required.' THEN
            RAISE EXCEPTION 'Test 5 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 5 - Error]: Rejected blank review text';

    -- Test 6: NULL rating
    BEGIN
        CALL create_review(v_m1_id, v_prod1_id, NULL::SMALLINT, 'Good', v_msg);
        RAISE EXCEPTION 'Test 6 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Rating is required.' THEN
            RAISE EXCEPTION 'Test 6 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 6 - Error]: Rejected NULL rating';

    -- Test 7: Rating below 1 (0)
    BEGIN
        CALL create_review(v_m1_id, v_prod1_id, 0::SMALLINT, 'Good', v_msg);
        RAISE EXCEPTION 'Test 7 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Rating must be between 1 and 5.' THEN
            RAISE EXCEPTION 'Test 7 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 7 - Error]: Rejected rating < 1';

    -- Test 8: Rating above 5 (6)
    BEGIN
        CALL create_review(v_m1_id, v_prod1_id, 6::SMALLINT, 'Good', v_msg);
        RAISE EXCEPTION 'Test 8 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Rating must be between 1 and 5.' THEN
            RAISE EXCEPTION 'Test 8 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 8 - Error]: Rejected rating > 5';

    -- Test 9: Member has not purchased the product at all (Member 2 on Product 1)
    BEGIN
        CALL create_review(v_m2_id, v_prod1_id, 4::SMALLINT, 'Never bought it', v_msg);
        RAISE EXCEPTION 'Test 9 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '42501' OR v_err <> 'You must purchase this product and complete the order before reviewing it.' THEN
            RAISE EXCEPTION 'Test 9 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 9 - Error]: Rejected review from member who never ordered product';

    -- Test 10: Order is PACKING (not COMPLETED) for Member 1 on Product 2
    BEGIN
        CALL create_review(v_m1_id, v_prod2_id, 4::SMALLINT, 'Still packing', v_msg);
        RAISE EXCEPTION 'Test 10 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '42501' OR v_err <> 'You must purchase this product and complete the order before reviewing it.' THEN
            RAISE EXCEPTION 'Test 10 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 10 - Error]: Rejected review for non-COMPLETED (PACKING) order';

    -- Test 11: Duplicate review by same member on same product
    BEGIN
        CALL create_review(v_m1_id, v_prod1_id, 4::SMALLINT, 'Second review', v_msg);
        RAISE EXCEPTION 'Test 11 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '23505' OR v_err <> 'You have already reviewed this product.' THEN
            RAISE EXCEPTION 'Test 11 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 11 - Error]: Rejected duplicate review for same member & product';

    -- =========================================================
    -- 3. GET_REVIEWS & GET_PRODUCT_REVIEWS: SUCCESS & ERROR CASES
    -- =========================================================

    -- Test 12: get_reviews returns Member 1's 2 reviews
    SELECT COUNT(*) INTO v_count FROM get_reviews(v_m1_id);
    IF v_count <> 2 THEN
        RAISE EXCEPTION 'Test 12 failed: expected 2 reviews, got %', v_count;
    END IF;
    RAISE NOTICE 'PASS [Test 12 - Success]: get_reviews returned member reviews';

    -- Test 13: get_reviews returns 0 rows for member with no reviews
    SELECT COUNT(*) INTO v_count FROM get_reviews(v_m2_id);
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'Test 13 failed: expected 0 reviews, got %', v_count;
    END IF;
    RAISE NOTICE 'PASS [Test 13 - Success]: get_reviews returned 0 rows for member without reviews';

    -- Test 14: get_reviews rejects invalid member_id
    BEGIN
        PERFORM * FROM get_reviews(-1);
        RAISE EXCEPTION 'Test 14 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Member ID is required.' THEN
            RAISE EXCEPTION 'Test 14 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 14 - Error]: get_reviews rejected negative member_id';

    -- Test 15: get_product_reviews returns review for Product 1
    SELECT COUNT(*) INTO v_count FROM get_product_reviews(v_prod1_id);
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'Test 15 failed: expected 1 review for product, got %', v_count;
    END IF;
    RAISE NOTICE 'PASS [Test 15 - Success]: get_product_reviews returned product reviews';

    -- Test 16: get_product_reviews rejects NULL product_id
    BEGIN
        PERFORM * FROM get_product_reviews(NULL);
        RAISE EXCEPTION 'Test 16 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Product ID is required.' THEN
            RAISE EXCEPTION 'Test 16 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 16 - Error]: get_product_reviews rejected NULL product_id';

    -- Test 17: get_product_reviews rejects non-existent product_id
    BEGIN
        PERFORM * FROM get_product_reviews(999999);
        RAISE EXCEPTION 'Test 17 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> 'P0002' OR v_err <> 'Product not found.' THEN
            RAISE EXCEPTION 'Test 17 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 17 - Error]: get_product_reviews rejected non-existent product_id';

    -- =========================================================
    -- 4. UPDATE_REVIEW: SUCCESS & ERROR CASES
    -- =========================================================

    -- Test 18: Owner updates their own review
    CALL update_review(v_m1_id, v_review_id, 4::SMALLINT, '   Updated review text   ', v_msg);
    IF v_msg <> 'Review updated successfully' THEN
        RAISE EXCEPTION 'Test 18 failed: unexpected message "%"', v_msg;
    END IF;

    SELECT rating, review_text INTO v_saved_rating, v_saved_text
    FROM public.review WHERE id = v_review_id;
    IF v_saved_rating <> 4 OR v_saved_text <> 'Updated review text' THEN
        RAISE EXCEPTION 'Test 18 failed: updated values mismatch';
    END IF;
    RAISE NOTICE 'PASS [Test 18 - Success]: Owner updated review rating and trimmed text';

    -- Test 19: Invalid member_id in update_review (0)
    BEGIN
        CALL update_review(0, v_review_id, 4::SMALLINT, 'Text', v_msg);
        RAISE EXCEPTION 'Test 19 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Member ID is required.' THEN
            RAISE EXCEPTION 'Test 19 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 19 - Error]: update_review rejected non-positive member_id';

    -- Test 20: Invalid review_id (<= 0)
    BEGIN
        CALL update_review(v_m1_id, 0, 4::SMALLINT, 'Text', v_msg);
        RAISE EXCEPTION 'Test 20 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Review ID is required.' THEN
            RAISE EXCEPTION 'Test 20 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 20 - Error]: update_review rejected non-positive review_id';

    -- Test 21: Blank review text in update_review
    BEGIN
        CALL update_review(v_m1_id, v_review_id, 4::SMALLINT, '   ', v_msg);
        RAISE EXCEPTION 'Test 21 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Review text is required.' THEN
            RAISE EXCEPTION 'Test 21 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 21 - Error]: update_review rejected blank review text';

    -- Test 22: NULL rating in update_review
    BEGIN
        CALL update_review(v_m1_id, v_review_id, NULL::SMALLINT, 'Text', v_msg);
        RAISE EXCEPTION 'Test 22 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Rating is required.' THEN
            RAISE EXCEPTION 'Test 22 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 22 - Error]: update_review rejected NULL rating';

    -- Test 23: Invalid rating in update_review (6)
    BEGIN
        CALL update_review(v_m1_id, v_review_id, 6::SMALLINT, 'Text', v_msg);
        RAISE EXCEPTION 'Test 23 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Rating must be between 1 and 5.' THEN
            RAISE EXCEPTION 'Test 23 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 23 - Error]: update_review rejected out-of-range rating';

    -- Test 24: Another member trying to update someone else's review
    BEGIN
        CALL update_review(v_m2_id, v_review_id, 2::SMALLINT, 'Hacked update', v_msg);
        RAISE EXCEPTION 'Test 24 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> 'P0002' OR v_err <> 'Review not found, or you do not have permission to update it.' THEN
            RAISE EXCEPTION 'Test 24 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 24 - Error]: Rejected update by non-owner';

    -- Test 25: Updating a non-existent review
    BEGIN
        CALL update_review(v_m1_id, 999999, 3::SMALLINT, 'Missing', v_msg);
        RAISE EXCEPTION 'Test 25 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> 'P0002' OR v_err <> 'Review not found, or you do not have permission to update it.' THEN
            RAISE EXCEPTION 'Test 25 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 25 - Error]: Rejected update of non-existent review';

    -- Test 26: Update blocked if order is no longer COMPLETED
    UPDATE public.sale_order SET status = 'CANCELLED' WHERE id = v_so_recheck;

    SELECT id INTO v_review3_id
    FROM public.review
    WHERE member_id = v_m1_id AND product_id = v_prod3_id;

    BEGIN
        CALL update_review(v_m1_id, v_review3_id, 3::SMALLINT, 'Try update', v_msg);
        RAISE EXCEPTION 'Test 26 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '42501' OR v_err <> 'You must purchase this product and complete the order before updating your review.' THEN
            RAISE EXCEPTION 'Test 26 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 26 - Error]: Rejected update when order is no longer COMPLETED';

    -- =========================================================
    -- 5. DELETE_REVIEW: ERROR & SUCCESS CASES (WITH CASCADE)
    -- =========================================================

    -- Attach a comment to v_review_id to verify cascade delete
    CALL create_comment(v_m2_id, v_prod1_id, v_review_id, NULL, 'Comment before review delete', v_msg);

    -- Test 27: Invalid member_id in delete_review
    BEGIN
        CALL delete_review(NULL, v_review_id, v_msg);
        RAISE EXCEPTION 'Test 27 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Member ID is required.' THEN
            RAISE EXCEPTION 'Test 27 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 27 - Error]: delete_review rejected NULL member_id';

    -- Test 28: Non-owner attempting to delete review
    BEGIN
        CALL delete_review(v_m2_id, v_review_id, v_msg);
        RAISE EXCEPTION 'Test 28 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '42501' OR v_err <> 'You cannot delete this review as you did not create it.' THEN
            RAISE EXCEPTION 'Test 28 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 28 - Error]: Rejected delete by non-owner';

    -- Test 29: Invalid review_id in delete_review
    BEGIN
        CALL delete_review(v_m1_id, -10, v_msg);
        RAISE EXCEPTION 'Test 29 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Review ID is required.' THEN
            RAISE EXCEPTION 'Test 29 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 29 - Error]: delete_review rejected negative review_id';

    -- Test 30: Owner deletes review -> succeeds and cascades to delete related comments
    CALL delete_review(v_m1_id, v_review_id, v_msg);
    IF v_msg <> 'Review successfully deleted' THEN
        RAISE EXCEPTION 'Test 30 failed: unexpected message "%"', v_msg;
    END IF;

    SELECT COUNT(*) INTO v_comment_count FROM public.comment WHERE review_id = v_review_id;
    IF v_comment_count <> 0 THEN
        RAISE EXCEPTION 'Test 30 failed: comments were not cascade-deleted';
    END IF;
    RAISE NOTICE 'PASS [Test 30 - Success]: Owner deleted review and cascaded comments';

    -- Test 31: Deleting already-deleted review fails gracefully
    BEGIN
        CALL delete_review(v_m1_id, v_review_id, v_msg);
        RAISE EXCEPTION 'Test 31 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> 'P0002' OR v_err <> 'Review not found.' THEN
            RAISE EXCEPTION 'Test 31 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 31 - Error]: Rejected deleting already-deleted review';

    RAISE NOTICE '=== ALL 31 REVIEW CRUD UNIT TESTS PASSED ===';
END;
$$;
ROLLBACK;
