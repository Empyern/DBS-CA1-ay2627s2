BEGIN;

DO $$
DECLARE
    v_role_id          INT;
    v_author_id        INT;
    v_commenter1_id    INT;
    v_commenter2_id    INT;
    v_product_id       INT;
    v_other_product_id INT;
    v_review_id        INT;
    v_review2_id       INT;

    v_msg              TEXT;
    v_err              TEXT;
    v_sqlstate         TEXT;
    v_count            INT;
    v_comment_text     TEXT;
    v_deleted_text     TEXT;
BEGIN
    RAISE NOTICE '=== Setting up Comment CRD Unit Test Fixtures ===';

    INSERT INTO public.member_role (name)
    VALUES ('ut_customer')
    RETURNING id INTO v_role_id;

    INSERT INTO public.member (username, email, dob, password, role, gender)
    VALUES ('ut_author', 'ut_author@example.com', '1995-01-01', 'pw123', v_role_id, 'M')
    RETURNING id INTO v_author_id;

    INSERT INTO public.member (username, email, dob, password, role, gender)
    VALUES ('ut_commenter1', 'ut_commenter1@example.com', '1996-02-02', 'pw123', v_role_id, 'F')
    RETURNING id INTO v_commenter1_id;

    INSERT INTO public.member (username, email, dob, password, role, gender)
    VALUES ('ut_commenter2', 'ut_commenter2@example.com', '1997-03-03', 'pw123', v_role_id, 'M')
    RETURNING id INTO v_commenter2_id;

    INSERT INTO public.product (name, unit_price, stock_quantity)
    VALUES ('UT Bottle A', 25.00, 10)
    RETURNING id INTO v_product_id;

    INSERT INTO public.product (name, unit_price, stock_quantity)
    VALUES ('UT Bottle B', 30.00, 10)
    RETURNING id INTO v_other_product_id;

    INSERT INTO public.review (rating, review_text, member_id, product_id)
    VALUES (5, 'Unit test review text', v_author_id, v_product_id)
    RETURNING id INTO v_review_id;

    INSERT INTO public.review (rating, review_text, member_id, product_id)
    VALUES (4, 'Second review on same product', v_commenter2_id, v_product_id)
    RETURNING id INTO v_review2_id;

    -- =========================================================
    -- CREATE_COMMENT: SUCCESS CASES
    -- =========================================================

    -- Test 1: Another member creates a top-level comment (with surrounding whitespace)
    CALL create_comment(v_commenter1_id, v_product_id, v_review_id, NULL, '   Great review!   ', v_msg);
    IF v_msg <> 'Comment successfully posted' THEN
        RAISE EXCEPTION 'Test 1 failed: unexpected message %', v_msg;
    END IF;

    SELECT comment INTO v_comment_text
    FROM public.comment
    WHERE product_id = v_product_id AND comment_id = 1;

    IF v_comment_text <> 'Great review!' THEN
        RAISE EXCEPTION 'Test 1 failed: expected trimmed text, got "%"', v_comment_text;
    END IF;
    RAISE NOTICE 'PASS [Test 1]: Top-level comment created and trimmed';

    -- Test 2: Review author replies to another member's comment (comment_id = 1)
    CALL create_comment(v_author_id, v_product_id, v_review_id, 1, 'Thank you!', v_msg);
    IF v_msg <> 'Comment successfully posted' THEN
        RAISE EXCEPTION 'Test 2 failed: unexpected message %', v_msg;
    END IF;
    RAISE NOTICE 'PASS [Test 2]: Review author replied to another member comment';

    -- Test 3: Third member replies to author's reply (comment_id = 2)
    CALL create_comment(v_commenter2_id, v_product_id, v_review_id, 2, 'Agreed!', v_msg);
    IF v_msg <> 'Comment successfully posted' THEN
        RAISE EXCEPTION 'Test 3 failed: unexpected message %', v_msg;
    END IF;
    RAISE NOTICE 'PASS [Test 3]: Nested reply created';

    -- =========================================================
    -- CREATE_COMMENT: ERROR CASES
    -- =========================================================

    -- Test 4: Invalid member ID (NULL / <= 0)
    BEGIN
        CALL create_comment(0, v_product_id, v_review_id, NULL, 'Hello', v_msg);
        RAISE EXCEPTION 'Test 4 failed: expected exception for invalid member ID';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Member ID is required.' THEN
            RAISE EXCEPTION 'Test 4 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 4]: Rejected non-positive member ID';

    -- Test 5: Invalid product ID (NULL)
    BEGIN
        CALL create_comment(v_commenter1_id, NULL, v_review_id, NULL, 'Hello', v_msg);
        RAISE EXCEPTION 'Test 5 failed: expected exception for NULL product ID';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Product ID is required.' THEN
            RAISE EXCEPTION 'Test 5 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 5]: Rejected NULL product ID';

    -- Test 6: Invalid review ID (NULL)
    BEGIN
        CALL create_comment(v_commenter1_id, v_product_id, NULL, NULL, 'Hello', v_msg);
        RAISE EXCEPTION 'Test 6 failed: expected exception for NULL review ID';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Review ID is required.' THEN
            RAISE EXCEPTION 'Test 6 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 6]: Rejected NULL review ID';

    -- Test 7: Blank comment message
    BEGIN
        CALL create_comment(v_commenter1_id, v_product_id, v_review_id, NULL, '    ', v_msg);
        RAISE EXCEPTION 'Test 7 failed: expected exception for blank comment';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Comment message is required.' THEN
            RAISE EXCEPTION 'Test 7 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 7]: Rejected blank comment message';

    -- Test 8: Non-positive parent comment ID
    BEGIN
        CALL create_comment(v_commenter1_id, v_product_id, v_review_id, 0, 'Hello', v_msg);
        RAISE EXCEPTION 'Test 8 failed: expected exception for parent_comment_id = 0';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Parent comment ID must be positive.' THEN
            RAISE EXCEPTION 'Test 8 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 8]: Rejected non-positive parent_comment_id';

    -- Test 9: Review does not belong to specified product
    BEGIN
        CALL create_comment(v_commenter1_id, v_other_product_id, v_review_id, NULL, 'Wrong product', v_msg);
        RAISE EXCEPTION 'Test 9 failed: expected exception for review/product mismatch';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> 'P0002' OR v_err <> 'The review does not belong to this product.' THEN
            RAISE EXCEPTION 'Test 9 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 9]: Rejected review/product mismatch';

    -- Test 10: Review author posting top-level comment on their own review
    BEGIN
        CALL create_comment(v_author_id, v_product_id, v_review_id, NULL, 'My own top comment', v_msg);
        RAISE EXCEPTION 'Test 10 failed: expected exception for author top-level comment';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '42501' OR v_err <> 'The review author cannot post a top-level comment on their own review.' THEN
            RAISE EXCEPTION 'Test 10 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 10]: Rejected review author top-level comment';

    -- Test 11: Non-existent parent comment ID
    BEGIN
        CALL create_comment(v_commenter1_id, v_product_id, v_review_id, 9999, 'Missing parent', v_msg);
        RAISE EXCEPTION 'Test 11 failed: expected exception for missing parent comment';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> 'P0002' OR v_err <> 'The parent comment does not exist for this review.' THEN
            RAISE EXCEPTION 'Test 11 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 11]: Rejected missing parent comment';

    -- Test 12: Parent comment belongs to a different review on the same product
    BEGIN
        CALL create_comment(v_commenter1_id, v_product_id, v_review2_id, 1, 'Cross-review parent', v_msg);
        RAISE EXCEPTION 'Test 12 failed: expected exception for cross-review parent comment';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> 'P0002' OR v_err <> 'The parent comment does not exist for this review.' THEN
            RAISE EXCEPTION 'Test 12 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 12]: Rejected parent comment from a different review on the same product';

    -- Test 13: Review author replying to their own comment (comment_id = 2)
    BEGIN
        CALL create_comment(v_author_id, v_product_id, v_review_id, 2, 'Replying to myself', v_msg);
        RAISE EXCEPTION 'Test 13 failed: expected exception for author self-reply';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '42501' OR v_err <> 'The review author can only reply to comments made by other members.' THEN
            RAISE EXCEPTION 'Test 13 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 13]: Rejected review author self-reply';

    -- =========================================================
    -- GET_COMMENTS: SUCCESS & ERROR CASES
    -- =========================================================

    -- Test 14: Fetch comments for valid review
    SELECT COUNT(*) INTO v_count
    FROM get_comments(v_review_id);

    IF v_count <> 3 THEN
        RAISE EXCEPTION 'Test 14 failed: expected 3 comments, got %', v_count;
    END IF;
    RAISE NOTICE 'PASS [Test 14]: get_comments returned 3 comments';

    -- Test 15: Invalid review ID (NULL)
    BEGIN
        PERFORM * FROM get_comments(NULL);
        RAISE EXCEPTION 'Test 15 failed: expected exception for NULL review ID';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Review ID is required.' THEN
            RAISE EXCEPTION 'Test 15 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 15]: get_comments rejected NULL review ID';

    -- Test 16: Non-existent review ID
    BEGIN
        PERFORM * FROM get_comments(999999);
        RAISE EXCEPTION 'Test 16 failed: expected exception for non-existent review';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> 'P0002' OR v_err <> 'Review not found.' THEN
            RAISE EXCEPTION 'Test 16 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 16]: get_comments rejected non-existent review';

    -- =========================================================
    -- DELETE_COMMENT: ERROR & SUCCESS CASES
    -- =========================================================

    -- Test 17: Invalid member ID in delete_comment
    BEGIN
        CALL delete_comment(NULL, v_product_id, 1, v_msg);
        RAISE EXCEPTION 'Test 17 failed: expected exception for NULL member ID';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Member ID is required.' THEN
            RAISE EXCEPTION 'Test 17 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 17]: delete_comment rejected NULL member ID';

    -- Test 18: Invalid product ID in delete_comment
    BEGIN
        CALL delete_comment(v_commenter1_id, 0, 1, v_msg);
        RAISE EXCEPTION 'Test 18 failed: expected exception for non-positive product ID';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Product ID is required.' THEN
            RAISE EXCEPTION 'Test 18 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 18]: delete_comment rejected non-positive product ID';

    -- Test 19: Invalid comment ID
    BEGIN
        CALL delete_comment(v_commenter1_id, v_product_id, -5, v_msg);
        RAISE EXCEPTION 'Test 19 failed: expected exception for negative comment ID';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Comment ID is required.' THEN
            RAISE EXCEPTION 'Test 19 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 19]: delete_comment rejected negative comment ID';

    -- Test 20: Non-existent comment ID
    BEGIN
        CALL delete_comment(v_commenter1_id, v_product_id, 99999, v_msg);
        RAISE EXCEPTION 'Test 20 failed: expected exception for non-existent comment ID';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> 'P0002' OR v_err <> 'Comment not found.' THEN
            RAISE EXCEPTION 'Test 20 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 20]: delete_comment rejected non-existent comment ID';

    -- Test 21: Another member attempting to delete someone else's comment
    BEGIN
        CALL delete_comment(v_commenter2_id, v_product_id, 1, v_msg);
        RAISE EXCEPTION 'Test 21 failed: expected exception for unauthorized delete';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '42501' OR v_err <> 'You can only delete comments that you posted.' THEN
            RAISE EXCEPTION 'Test 21 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 21]: Rejected delete by non-owner';

    -- Test 22: Owner soft-deletes their comment (comment_id = 1) and preserves thread
    CALL delete_comment(v_commenter1_id, v_product_id, 1, v_msg);
    IF v_msg <> 'Comment successfully deleted' THEN
        RAISE EXCEPTION 'Test 22 failed: unexpected message %', v_msg;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM get_comments(v_review_id);

    SELECT comment INTO v_deleted_text
    FROM get_comments(v_review_id)
    WHERE comment_id = 1;

    IF v_count <> 3 OR v_deleted_text IS NOT NULL THEN
        RAISE EXCEPTION 'Test 22 failed: expected count=3 and comment=NULL after soft delete, got count=%, text="%"',
            v_count, v_deleted_text;
    END IF;
    RAISE NOTICE 'PASS [Test 22]: Owner soft-deleted comment (comment set to NULL, thread preserved)';

    -- Test 23: Deleting an already-deleted comment
    BEGIN
        CALL delete_comment(v_commenter1_id, v_product_id, 1, v_msg);
        RAISE EXCEPTION 'Test 23 failed: expected exception for already deleted comment';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '23505' OR v_err <> 'Comment has already been deleted.' THEN
            RAISE EXCEPTION 'Test 23 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 23]: Rejected duplicate deletion';

    RAISE NOTICE '=== ALL 23 COMMENT CRD UNIT TESTS PASSED ===';
END;
$$;

ROLLBACK;
