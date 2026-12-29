-- Disposable local database only. Includes baseline near-delivery regression.
\set ON_ERROR_STOP on
\ir near_weight_fee_test.sql
ALTER TABLE public.phi_van_chuyen ADD COLUMN phan_tram_san numeric DEFAULT 20;
\ir ../patch_truck_default_fee.sql
DO $$ BEGIN
  EXECUTE replace(pg_get_functiondef('public.ap_dung_phi_mac_dinh_xe_tai()'::regprocedure),
    'NEW.khoang_cach_km>50', 'NEW.khoang_cach_km>30');
END $$;
UPDATE public.phi_van_chuyen SET phi_xe_tai = 40000;
UPDATE public.vi SET so_du = 2000000;

-- Reproduce the actual bug: trigger saves 61,000, old RPC debits only 30,000.
DO $$ DECLARE r record; b numeric; BEGIN
  SELECT so_du INTO b FROM public.vi WHERE khach_hang_id = 1;
  SELECT * INTO r FROM public.tao_don_hang_khach_hang(
    'Sender','A','1','Receiver','B','2',5.9,0,1,0,100,10,106,11,107,NULL,'VI');
  ASSERT r.phi_van_chuyen = 61000;
  ASSERT (SELECT so_du FROM public.vi WHERE khach_hang_id = 1) = b - 30000;
END $$;
CREATE TEMP TABLE before_patch AS SELECT
  (SELECT jsonb_agg(to_jsonb(dh) ORDER BY dh.id) FROM public.don_hang dh) AS orders,
  (SELECT jsonb_agg(to_jsonb(gd) ORDER BY gd.don_hang_id) FROM public.giao_dich_vi gd) AS ledger,
  (SELECT so_du FROM public.vi WHERE khach_hang_id = 1) AS balance;
\ir ../migrations/20261225000028_truck_fee_matches_wallet_payment.sql
\ir ../migrations/20261225000028_truck_fee_matches_wallet_payment.sql
DO $$ BEGIN
  ASSERT (SELECT orders FROM before_patch) = (SELECT jsonb_agg(to_jsonb(dh) ORDER BY dh.id) FROM public.don_hang dh);
  ASSERT (SELECT ledger FROM before_patch) = (SELECT jsonb_agg(to_jsonb(gd) ORDER BY gd.don_hang_id) FROM public.giao_dich_vi gd);
  ASSERT (SELECT balance FROM before_patch) = (SELECT so_du FROM public.vi WHERE khach_hang_id = 1);
END $$;

CREATE TRIGGER test_cancel_refund AFTER UPDATE OF trang_thai ON public.don_hang
  FOR EACH ROW EXECUTE FUNCTION public.hoan_tien_vi_khi_huy_don();
DO $test$
DECLARE
  w numeric; fee numeric; r record; b numeric; n bigint; rejected boolean := false;
BEGIN
  FOREACH w IN ARRAY ARRAY[0.5,1.0,1.9,5.9,100.0] LOOP
    fee := 40000 + CASE WHEN w < 1 THEN 0 ELSE floor(w) * 4200 END;
    SELECT so_du INTO b FROM public.vi WHERE khach_hang_id = 1;
    SELECT * INTO r FROM public.tao_don_hang_khach_hang(
      'Sender','A','1','Receiver','B','2',w,0,1,20000,100,10,106,11,107,NULL,'VI');
    ASSERT r.phi_van_chuyen = fee;
    ASSERT (SELECT so_tien FROM public.giao_dich_vi WHERE don_hang_id = r.id) = fee;
    ASSERT (SELECT so_du FROM public.vi WHERE khach_hang_id = 1) = b - fee;
  END LOOP;
  -- Refund exactly the actual debit, once, not more than the customer paid.
  SELECT so_du INTO b FROM public.vi WHERE khach_hang_id = 1;
  UPDATE public.don_hang SET trang_thai = 'DA_HUY' WHERE id = r.id;
  UPDATE public.don_hang SET trang_thai = 'DA_HUY' WHERE id = r.id;
  ASSERT (SELECT so_du FROM public.vi WHERE khach_hang_id = 1) = b + fee;
  ASSERT (SELECT count(*) FROM public.giao_dich_vi WHERE don_hang_id = r.id AND loai = 'HOAN_THANH_TOAN_DON_HANG') = 1;

  -- Lower custom base fee: enough funds for 20,000 must not require old 30,000.
  UPDATE public.phi_van_chuyen SET phi_xe_tai = 20000;
  UPDATE public.vi SET so_du = 25000 WHERE khach_hang_id = 1;
  SELECT * INTO r FROM public.tao_don_hang_khach_hang(
    'Sender','A','1','Receiver','B','2',0.5,0,1,0,100,10,106,11,107,NULL,'VI');
  ASSERT r.phi_van_chuyen = 20000;
  ASSERT (SELECT so_du FROM public.vi WHERE khach_hang_id = 1) = 5000;

  UPDATE public.phi_van_chuyen SET phi_xe_tai = 40000;
  UPDATE public.vi SET so_du = 40000 WHERE khach_hang_id = 1;
  SELECT count(*) INTO n FROM public.don_hang;
  BEGIN
    PERFORM public.tao_don_hang_khach_hang(
      'Sender','A','1','Receiver','B','2',5.9,0,1,0,100,10,106,11,107,NULL,'VI');
  EXCEPTION WHEN raise_exception THEN rejected := true;
  END;
  ASSERT rejected, 'Must require weight-inclusive balance';
  ASSERT (SELECT count(*) FROM public.don_hang) = n;
  ASSERT (SELECT so_du FROM public.vi WHERE khach_hang_id = 1) = 40000;

  -- Cash orders use the same stored price but do not debit customer wallet.
  SELECT * INTO r FROM public.tao_don_hang_khach_hang(
    'Sender','A','1','Receiver','B','2',5.9,0,1,0,100,10,106,11,107,NULL,'TIEN_MAT');
  ASSERT r.phi_van_chuyen = 61000;
  ASSERT (SELECT so_du FROM public.vi WHERE khach_hang_id = 1) = 40000;
  ASSERT NOT EXISTS (SELECT FROM public.giao_dich_vi WHERE don_hang_id = r.id);
END;
$test$;
SELECT 'truck fee, wallet, ledger, refunds, cash and repeat migration: PASS' AS result;

-- A later trigger changes the final stored price: debit that result, or roll
-- back everything if the wallet only covered the pre-trigger quote.
CREATE FUNCTION public.test_final_price() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.ghi_chu = 'TEST_FINAL_PRICE' THEN NEW.phi_van_chuyen := NEW.phi_van_chuyen + 5000; END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER zz_test_final_price BEFORE INSERT ON public.don_hang
  FOR EACH ROW EXECUTE FUNCTION public.test_final_price();
DO $$ DECLARE r record; n bigint; rejected boolean := false; BEGIN
  UPDATE public.vi SET so_du = 100000 WHERE khach_hang_id = 1;
  SELECT * INTO r FROM public.tao_don_hang_khach_hang(
    'Sender','A','1','Receiver','B','2',5.9,0,1,0,100,10,106,11,107,'TEST_FINAL_PRICE','VI');
  ASSERT r.phi_van_chuyen = 66000;
  ASSERT (SELECT so_du FROM public.vi WHERE khach_hang_id = 1) = 34000;
  ASSERT (SELECT so_tien FROM public.giao_dich_vi WHERE don_hang_id = r.id) = 66000;
  UPDATE public.vi SET so_du = 65000 WHERE khach_hang_id = 1;
  SELECT count(*) INTO n FROM public.don_hang;
  BEGIN
    PERFORM public.tao_don_hang_khach_hang(
      'Sender','A','1','Receiver','B','2',5.9,0,1,0,100,10,106,11,107,'TEST_FINAL_PRICE','VI');
  EXCEPTION WHEN raise_exception THEN rejected := true;
  END;
  ASSERT rejected;
  ASSERT (SELECT count(*) FROM public.don_hang) = n;
  ASSERT (SELECT so_du FROM public.vi WHERE khach_hang_id = 1) = 65000;
END $$;
SELECT 'post-trigger canonical fee and atomic rollback: PASS' AS result;
