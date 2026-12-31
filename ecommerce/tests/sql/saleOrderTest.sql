BEGIN;
DO $$
DECLARE
    v_role_id      INT;
    v_m_alice      INT;
    v_m_bob        INT;
    v_m_charlie    INT;
    v_prod_classic INT;
    v_prod_sports  INT;
    v_so1          INT;
    v_so2          INT;
    v_so3          INT;
    v_so4          INT;
    v_before_cnt   INT;
    v_after_cnt    INT;
    v_count        INT;
    v_first_name   VARCHAR;
    v_total_amt    NUMERIC;
    v_tot_orders   INT;
    v_tot_cust     INT;
    v_tot_rev      NUMERIC;
    v_aov          NUMERIC;
    v_err          TEXT;
    v_sqlstate     TEXT;
BEGIN
    RAISE NOTICE '=== Setting up get_sale_order_summary Unit Test Fixtures ===';

    -- Check baseline row count before inserting test fixtures
    SELECT COUNT(*) INTO v_before_cnt FROM get_sale_order_summary();

    INSERT INTO public.member_role (name)
    VALUES ('ut_summary_user')
    RETURNING id INTO v_role_id;

    INSERT INTO public.member (username, email, dob, password, role, gender)
    VALUES ('ut_alice', 'ut_alice@example.com', '1996-01-01', 'pw', v_role_id, 'F')
    RETURNING id INTO v_m_alice;

    INSERT INTO public.member (username, email, dob, password, role, gender)
    VALUES ('ut_bob', 'ut_bob@example.com', '1994-05-05', 'pw', v_role_id, 'M')
    RETURNING id INTO v_m_bob;

    INSERT INTO public.member (username, email, dob, password, role, gender)
    VALUES ('ut_charlie', 'ut_charlie@example.com', '1992-09-09', 'pw', v_role_id, 'M')
    RETURNING id INTO v_m_charlie;

    INSERT INTO public.product (name, unit_price, stock_quantity, product_type)
    VALUES ('UT Classic 500ml', 10.00, 50, 'Classic Bottle')
    RETURNING id INTO v_prod_classic;

    INSERT INTO public.product (name, unit_price, stock_quantity, product_type)
    VALUES ('UT Sports 750ml', 50.00, 50, 'Sports Bottle')
    RETURNING id INTO v_prod_sports;

    -- Order 1: ut_bob (M), Classic Bottle, qty 1 ($10), 2099-01-05, PACKING
    INSERT INTO public.sale_order (member_id, order_datetime, status)
    VALUES (v_m_bob, '2099-01-05 10:00:00', 'PACKING')
    RETURNING id INTO v_so1;
    INSERT INTO public.sale_order_item (sale_order_id, product_id, quantity)
    VALUES (v_so1, v_prod_classic, 1);

    -- Order 2: ut_alice (F), Sports Bottle, qty 2 ($100), 2099-01-08 23:59:59 (end-of-day boundary), COMPLETED
    INSERT INTO public.sale_order (member_id, order_datetime, status)
    VALUES (v_m_alice, '2099-01-08 23:59:59', 'COMPLETED')
    RETURNING id INTO v_so2;
    INSERT INTO public.sale_order_item (sale_order_id, product_id, quantity)
    VALUES (v_so2, v_prod_sports, 2);

    -- Order 3: ut_charlie (M), Classic Bottle, qty 4 ($40), 2099-01-10, CANCELLED
    INSERT INTO public.sale_order (member_id, order_datetime, status)
    VALUES (v_m_charlie, '2099-01-10 15:30:00', 'CANCELLED')
    RETURNING id INTO v_so3;
    INSERT INTO public.sale_order_item (sale_order_id, product_id, quantity)
    VALUES (v_so3, v_prod_classic, 4);

    -- Order 4: ut_alice (F, repeat customer), multi-item order (Classic qty 2 = $20 + Sports qty 1 = $50 -> $70 total), 2099-02-05, COMPLETED
    INSERT INTO public.sale_order (member_id, order_datetime, status)
    VALUES (v_m_alice, '2099-02-05 14:00:00', 'COMPLETED')
    RETURNING id INTO v_so4;
    INSERT INTO public.sale_order_item (sale_order_id, product_id, quantity)
    VALUES (v_so4, v_prod_classic, 2),
           (v_so4, v_prod_sports, 1);

    -- =========================================================
    -- SUCCESS CASES: JOINS, FILTERS & COMBINATIONS
    -- =========================================================

    -- Test 1: No filters (default parameters) includes all 5 newly joined line-item rows (4 orders)
    SELECT COUNT(*) INTO v_after_cnt FROM get_sale_order_summary();
    IF v_after_cnt <> v_before_cnt + 5 THEN
        RAISE EXCEPTION 'Test 1 failed: expected %, got %', v_before_cnt + 5, v_after_cnt;
    END IF;
    RAISE NOTICE 'PASS [Test 1 - Success]: Default call returned all joined rows';

    -- Test 2: Date range filter (inclusive bounds including 23:59:59 on end date + whitespace trimming)
    SELECT COUNT(*) INTO v_count
    FROM get_sale_order_summary(p_start_date => ' 2099-01-05 ', p_end_date => ' 2099-01-08 ');
    IF v_count <> 2 THEN
        RAISE EXCEPTION 'Test 2 failed: expected 2 rows in date range, got %', v_count;
    END IF;
    RAISE NOTICE 'PASS [Test 2 - Success]: Inclusive date range (including 23:59:59 end-of-day) & whitespace trimming';

    -- Test 3: Blank string filters treated as NULL (no filtering)
    SELECT COUNT(*) INTO v_count
    FROM get_sale_order_summary('   ', '', ' ', '  ', '', '  ');
    IF v_count <> v_before_cnt + 5 THEN
        RAISE EXCEPTION 'Test 3 failed: blank filters should return all rows';
    END IF;
    RAISE NOTICE 'PASS [Test 3 - Success]: Blank/whitespace parameters default to unfiltered';

    -- Test 4: Filter by product_type + verify total_amount calculation
    SELECT COUNT(*), MAX(total_amount) INTO v_count, v_total_amt
    FROM get_sale_order_summary('2099-01-01', '2099-01-31', 'Sports Bottle', NULL, NULL, 'order_date');
    IF v_count <> 1 OR v_total_amt <> 100.00 THEN
        RAISE EXCEPTION 'Test 4 failed: expected 1 row with total_amount=100.00, got count=%, amt=%', v_count, v_total_amt;
    END IF;
    RAISE NOTICE 'PASS [Test 4 - Success]: Filtered by product_type and verified total_amount (qty * unit_price)';

    -- Test 5: Combined filters (date range + product_type + gender + status) + whitespace trimming
    SELECT COUNT(*), MIN(customer_name) INTO v_count, v_first_name
    FROM get_sale_order_summary('2099-01-01', '2099-01-31', ' Classic Bottle ', ' M ', ' CANCELLED ', ' order_date ');
    IF v_count <> 1 OR v_first_name <> 'ut_charlie' THEN
        RAISE EXCEPTION 'Test 5 failed: expected ut_charlie, got count=%, name=%', v_count, v_first_name;
    END IF;
    RAISE NOTICE 'PASS [Test 5 - Success]: Combined multi-attribute filter with whitespace trimming matched exact record';

    -- Test 6: Filter matching zero rows returns empty set cleanly
    SELECT COUNT(*) INTO v_count
    FROM get_sale_order_summary('2099-01-01', '2099-01-31', 'Tea Bottle', 'F', 'COMPLETED', 'order_date');
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'Test 6 failed: expected 0 rows, got %', v_count;
    END IF;
    RAISE NOTICE 'PASS [Test 6 - Success]: Non-matching filter returns 0 rows cleanly';

    -- =========================================================
    -- SUCCESS CASES: GROUPING & AGGREGATION (SUMMARY STATS)
    -- =========================================================

    -- Test 7: Grouping & aggregation across multi-item order, repeat customer, and mixed statuses
    -- Range 2099-01-01..2099-02-28 has 5 line items across 4 orders (so1..so4), 3 distinct customers,
    -- and 2 COMPLETED orders (so2 = $100, so4 = $20 + $50 = $70) -> total_revenue = $170, AOV = $85.
    SELECT COUNT(*), MAX(total_orders), MAX(total_customers), MAX(total_revenue), MAX(average_order_value)
    INTO v_count, v_tot_orders, v_tot_cust, v_tot_rev, v_aov
    FROM get_sale_order_summary('2099-01-01', '2099-02-28');
    IF v_count <> 5 OR v_tot_orders <> 4 OR v_tot_cust <> 3 OR v_tot_rev <> 170.00 OR v_aov <> 85.00 THEN
        RAISE EXCEPTION 'Test 7 failed: expected rows=5, orders=4, cust=3, rev=170.00, aov=85.00; got rows=%, orders=%, cust=%, rev=%, aov=%',
            v_count, v_tot_orders, v_tot_cust, v_tot_rev, v_aov;
    END IF;
    RAISE NOTICE 'PASS [Test 7 - Success]: Grouped multi-item order & aggregated distinct orders/customers, COMPLETED revenue, and AOV';

    -- Test 8: Zero COMPLETED orders in filtered set (PACKING only) returns 0 revenue & 0 AOV without division by zero
    SELECT total_orders, total_customers, total_revenue, average_order_value
    INTO v_tot_orders, v_tot_cust, v_tot_rev, v_aov
    FROM get_sale_order_summary('2099-01-01', '2099-02-28', NULL, NULL, 'PACKING')
    LIMIT 1;
    IF v_tot_orders <> 1 OR v_tot_cust <> 1 OR v_tot_rev <> 0 OR v_aov <> 0 THEN
        RAISE EXCEPTION 'Test 8 failed: expected orders=1, cust=1, rev=0, aov=0; got orders=%, cust=%, rev=%, aov=%',
            v_tot_orders, v_tot_cust, v_tot_rev, v_aov;
    END IF;
    RAISE NOTICE 'PASS [Test 8 - Success]: Zero COMPLETED orders returned 0 revenue and 0 AOV cleanly';

    -- Test 9: Aggregates dynamically reflect product_type filter on a multi-item order
    SELECT total_orders, total_customers, total_revenue, average_order_value
    INTO v_tot_orders, v_tot_cust, v_tot_rev, v_aov
    FROM get_sale_order_summary('2099-02-01', '2099-02-28', 'Classic Bottle')
    LIMIT 1;
    IF v_tot_orders <> 1 OR v_tot_cust <> 1 OR v_tot_rev <> 20.00 OR v_aov <> 20.00 THEN
        RAISE EXCEPTION 'Test 9 failed: expected filtered multi-item order rev=20.00, aov=20.00; got orders=%, cust=%, rev=%, aov=%',
            v_tot_orders, v_tot_cust, v_tot_rev, v_aov;
    END IF;
    RAISE NOTICE 'PASS [Test 9 - Success]: Filtered multi-item order aggregated only matching line items';

    -- =========================================================
    -- SUCCESS CASES: ALL SORTING OPTIONS
    -- =========================================================

    -- Test 10: Sort by order_date DESC (ut_charlie = 2099-01-10)
    SELECT customer_name INTO v_first_name
    FROM get_sale_order_summary('2099-01-01', '2099-01-31', NULL, NULL, NULL, 'order_date')
    LIMIT 1;
    IF v_first_name <> 'ut_charlie' THEN
        RAISE EXCEPTION 'Test 10 failed: expected ut_charlie first by order_date DESC, got %', v_first_name;
    END IF;
    RAISE NOTICE 'PASS [Test 10 - Success]: Sort by order_date DESC';

    -- Test 11: Sort by total_amount DESC (ut_alice = $100)
    SELECT customer_name INTO v_first_name
    FROM get_sale_order_summary('2099-01-01', '2099-01-31', NULL, NULL, NULL, 'total_amount')
    LIMIT 1;
    IF v_first_name <> 'ut_alice' THEN
        RAISE EXCEPTION 'Test 11 failed: expected ut_alice first by total_amount DESC, got %', v_first_name;
    END IF;
    RAISE NOTICE 'PASS [Test 11 - Success]: Sort by total_amount DESC';

    -- Test 12: Sort by customer_name ASC (ut_alice < ut_bob < ut_charlie)
    SELECT customer_name INTO v_first_name
    FROM get_sale_order_summary('2099-01-01', '2099-01-31', NULL, NULL, NULL, 'customer_name')
    LIMIT 1;
    IF v_first_name <> 'ut_alice' THEN
        RAISE EXCEPTION 'Test 12 failed: expected ut_alice first by customer_name ASC, got %', v_first_name;
    END IF;
    RAISE NOTICE 'PASS [Test 12 - Success]: Sort by customer_name ASC';

    -- Test 13: Sort by status ASC (CANCELLED < COMPLETED < PACKING -> ut_charlie)
    SELECT customer_name INTO v_first_name
    FROM get_sale_order_summary('2099-01-01', '2099-01-31', NULL, NULL, NULL, 'status')
    LIMIT 1;
    IF v_first_name <> 'ut_charlie' THEN
        RAISE EXCEPTION 'Test 13 failed: expected ut_charlie first by status ASC, got %', v_first_name;
    END IF;
    RAISE NOTICE 'PASS [Test 13 - Success]: Sort by status ASC';

    -- =========================================================
    -- ERROR CASES: INPUT VALIDATION
    -- =========================================================

    -- Test 14: Invalid start_date format
    BEGIN
        PERFORM * FROM get_sale_order_summary('01-01-2025');
        RAISE EXCEPTION 'Test 14 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Start date must be a valid YYYY-MM-DD date.' THEN
            RAISE EXCEPTION 'Test 14 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 14 - Error]: Rejected invalid start_date format';

    -- Test 15: Non-existent calendar date (Feb 30)
    BEGIN
        PERFORM * FROM get_sale_order_summary('2025-02-30');
        RAISE EXCEPTION 'Test 15 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Start date must be a valid YYYY-MM-DD date.' THEN
            RAISE EXCEPTION 'Test 15 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 15 - Error]: Rejected invalid calendar start_date (2025-02-30)';

    -- Test 16: Invalid end_date format
    BEGIN
        PERFORM * FROM get_sale_order_summary(NULL, '2025/01/01');
        RAISE EXCEPTION 'Test 16 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'End date must be a valid YYYY-MM-DD date.' THEN
            RAISE EXCEPTION 'Test 16 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 16 - Error]: Rejected invalid end_date format';

    -- Test 17: Invalid end_date calendar date (non-leap-year Feb 29)
    BEGIN
        PERFORM * FROM get_sale_order_summary(NULL, '2025-02-29');
        RAISE EXCEPTION 'Test 17 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'End date must be a valid YYYY-MM-DD date.' THEN
            RAISE EXCEPTION 'Test 17 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 17 - Error]: Rejected non-leap-year end_date (2025-02-29)';

    -- Test 18: start_date after end_date
    BEGIN
        PERFORM * FROM get_sale_order_summary('2025-02-01', '2025-01-01');
        RAISE EXCEPTION 'Test 18 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Start date cannot be after end date.' THEN
            RAISE EXCEPTION 'Test 18 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 18 - Error]: Rejected start_date > end_date';

    -- Test 19: Invalid product_type
    BEGIN
        PERFORM * FROM get_sale_order_summary(p_product_type => 'Unknown Bottle');
        RAISE EXCEPTION 'Test 19 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Invalid product category.' THEN
            RAISE EXCEPTION 'Test 19 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 19 - Error]: Rejected invalid product_type';

    -- Test 20: Invalid gender filter
    BEGIN
        PERFORM * FROM get_sale_order_summary(p_gender => 'X');
        RAISE EXCEPTION 'Test 20 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Invalid gender filter.' THEN
            RAISE EXCEPTION 'Test 20 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 20 - Error]: Rejected invalid gender filter';

    -- Test 21: Lowercase gender filter rejected
    BEGIN
        PERFORM * FROM get_sale_order_summary(p_gender => 'm');
        RAISE EXCEPTION 'Test 21 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Invalid gender filter.' THEN
            RAISE EXCEPTION 'Test 21 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 21 - Error]: Rejected lowercase gender filter';

    -- Test 22: Invalid status filter
    BEGIN
        PERFORM * FROM get_sale_order_summary(p_status => 'SHIPPED');
        RAISE EXCEPTION 'Test 22 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Invalid order status filter.' THEN
            RAISE EXCEPTION 'Test 22 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 22 - Error]: Rejected invalid order status filter';

    -- Test 23: Lowercase status filter rejected
    BEGIN
        PERFORM * FROM get_sale_order_summary(p_status => 'completed');
        RAISE EXCEPTION 'Test 23 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Invalid order status filter.' THEN
            RAISE EXCEPTION 'Test 23 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 23 - Error]: Rejected lowercase order status filter';

    -- Test 24: Invalid sort option
    BEGIN
        PERFORM * FROM get_sale_order_summary(p_sort_by => 'random_col');
        RAISE EXCEPTION 'Test 24 failed: expected exception';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_sqlstate = RETURNED_SQLSTATE, v_err = MESSAGE_TEXT;
        IF v_sqlstate <> '22023' OR v_err <> 'Invalid sort option.' THEN
            RAISE EXCEPTION 'Test 24 failed: got [%] "%"', v_sqlstate, v_err;
        END IF;
    END;
    RAISE NOTICE 'PASS [Test 24 - Error]: Rejected invalid sort option';

    RAISE NOTICE '=== ALL 24 SUMMARIZED DATA TESTS PASSED ===';
END;
$$;
ROLLBACK;
