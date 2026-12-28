-- Run only against a disposable local test database, never production.
\set ON_ERROR_STOP on
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$
  SELECT '00000000-0000-0000-0000-000000000001'::uuid
$$;
CREATE TABLE public.phi_van_chuyen(id bigint PRIMARY KEY, phi_van_chuyen numeric, phi_moi_kg numeric);
INSERT INTO public.phi_van_chuyen VALUES (1, 5000, 4200);
CREATE TABLE public.khach_hang(id bigint PRIMARY KEY, auth_user_id uuid, trang_thai text);
INSERT INTO public.khach_hang VALUES (1, auth.uid(), 'HOAT_DONG');
CREATE TABLE public.vi(id bigserial PRIMARY KEY, khach_hang_id bigint UNIQUE, so_du numeric DEFAULT 0, ngay_cap_nhat timestamptz);
INSERT INTO public.vi(khach_hang_id, so_du) VALUES (1, 1000000);
CREATE TABLE public.don_hang(
  id bigserial PRIMARY KEY, ma_van_don varchar, ma_qr uuid DEFAULT gen_random_uuid(),
  khach_hang_id bigint, nguoi_gui_ten text, nguoi_gui_dia_chi text, nguoi_gui_sdt text,
  nguoi_nhan_ten text, nguoi_nhan_dia_chi text, nguoi_nhan_sdt text,
  can_nang numeric, gia_tri_hang numeric, phi_van_chuyen numeric, cod numeric,
  kho_gui_id bigint, kho_dich_id bigint, kho_trung_tam_gui_id bigint, kho_trung_tam_dich_id bigint,
  khoang_cach_km numeric, phuong_tien varchar, nguoi_gui_vi_do double precision,
  nguoi_gui_kinh_do double precision, nguoi_nhan_vi_do double precision, nguoi_nhan_kinh_do double precision,
  trang_thai varchar, phuong_thuc_thanh_toan text, trang_thai_thanh_toan text, ghi_chu text,
  ngay_tao timestamptz DEFAULT now()
);
CREATE TABLE public.giao_dich_vi(vi_id bigint, don_hang_id bigint, loai text, so_tien numeric, so_du_sau numeric, noi_dung text);
CREATE FUNCTION public.tim_kho_theo_dia_chi(text, bigint DEFAULT NULL) RETURNS bigint LANGUAGE sql AS $$ SELECT 1::bigint $$;
CREATE FUNCTION public.tim_kho_trung_tam(bigint) RETURNS bigint LANGUAGE sql AS $$ SELECT 1::bigint $$;
\ir ../migrations/20261112000001_fix_customer_wallet_order_ambiguity.sql
-- Fixture mirrors the already-deployed 30 km policy without unrelated schema.
DO $$ DECLARE f record; BEGIN
  FOR f IN SELECT oid FROM pg_proc WHERE proname = 'tao_don_hang_khach_hang' LOOP
    EXECUTE replace(pg_get_functiondef(f.oid), 'p_khoang_cach_km <= 50', 'p_khoang_cach_km <= 30');
  END LOOP;
END $$;
\ir near_weight_legacy_overload_fixture.sql
CREATE TEMP TABLE legacy_function_before AS
  SELECT pg_get_functiondef('public.tao_don_hang_khach_hang(text,text,text,text,text,text,numeric,numeric,numeric,numeric,numeric,text)'::regprocedure) AS definition;
INSERT INTO public.don_hang(ma_van_don, phi_van_chuyen) VALUES ('OLD', 4750);
\ir ../migrations/20261225000027_near_delivery_shared_weight_fee.sql
\ir ../migrations/20261225000027_near_delivery_shared_weight_fee.sql

DO $test$
DECLARE
  r record;
  w numeric;
  expected numeric;
  balance_before numeric;
  count_before bigint;
  rejected boolean := false;
BEGIN
  ASSERT (SELECT definition FROM legacy_function_before) = pg_get_functiondef(
    'public.tao_don_hang_khach_hang(text,text,text,text,text,text,numeric,numeric,numeric,numeric,numeric,text)'::regprocedure),
    'Do not modify historical overload that the current app does not call';
  FOREACH w IN ARRAY ARRAY[0.5, 1.0, 1.9, 5.0, 100.0] LOOP
    expected := 4750 + CASE WHEN w < 1 THEN 0 ELSE floor(w) * 4200 END;
    SELECT so_du INTO balance_before FROM public.vi WHERE khach_hang_id = 1;
    SELECT * INTO r FROM public.tao_don_hang_khach_hang(
      'Sender', 'Sender address', '0900000001', 'Receiver', 'Receiver address', '0900000002',
      w, 0, 1, 20000, 0.95, 10.7, 106.7, 10.71, 106.71, NULL, 'VI');
    ASSERT r.phi_van_chuyen = expected, 'Server must ignore supplied fee and include weight';
    ASSERT r.phuong_tien = 'XE_MAY';
    ASSERT (SELECT so_du FROM public.vi WHERE khach_hang_id = 1) = balance_before - expected, 'Wallet debit mismatch';
    ASSERT (SELECT so_tien FROM public.giao_dich_vi WHERE don_hang_id = r.id) = expected, 'Ledger mismatch';
  END LOOP;
  ASSERT (SELECT phi_van_chuyen FROM public.don_hang WHERE ma_van_don = 'OLD') = 4750, 'Old order changed';
  SELECT so_du INTO balance_before FROM public.vi WHERE khach_hang_id = 1;
  SELECT count(*) INTO count_before FROM public.don_hang;
  BEGIN
    PERFORM public.tao_don_hang_khach_hang(
      'Sender', 'A', '1', 'Receiver', 'B', '2', 10000, 0, 1, 0, 0.95, 10.7, 106.7, 10.71, 106.71, NULL, 'VI');
  EXCEPTION WHEN raise_exception THEN rejected := true;
  END;
  ASSERT rejected, 'Insufficient balance should fail before creating order';
  ASSERT (SELECT count(*) FROM public.don_hang) = count_before;
  ASSERT (SELECT so_du FROM public.vi WHERE khach_hang_id = 1) = balance_before;
  ASSERT NOT has_function_privilege('authenticated', 'public.phi_khoi_luong_dung_chung(numeric)', 'EXECUTE');
  ASSERT NOT has_function_privilege('anon', 'public.phi_khoi_luong_dung_chung(numeric)', 'EXECUTE');
END;
$test$;
SELECT 'near weight fee, wallet, ledger and repeat migration: PASS' AS result;
