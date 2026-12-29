-- Fix NEW orders only. No historical wallet balance/transaction is rewritten.
BEGIN;
CREATE OR REPLACE FUNCTION public.phi_xe_tai_theo_khoi_luong(p_can_nang numeric)
RETURNS numeric LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public
AS $function$
DECLARE
  v_base numeric;
  v_per_kg numeric;
BEGIN
  IF p_can_nang IS NULL OR p_can_nang <= 0
     OR p_can_nang::text IN ('NaN', 'Infinity', '-Infinity') THEN
    RAISE EXCEPTION 'Khối lượng phải lớn hơn 0 và hợp lệ';
  END IF;
  SELECT COALESCE(pvc.phi_xe_tai, 30000), COALESCE(pvc.phi_moi_kg, 3000)
    INTO v_base, v_per_kg FROM public.phi_van_chuyen pvc WHERE pvc.id = 1;
  IF NOT FOUND OR v_base < 0 OR v_per_kg < 0 THEN
    RAISE EXCEPTION 'Chưa cấu hình phí xe tải hợp lệ';
  END IF;
  RETURN v_base + CASE WHEN p_can_nang < 1 THEN 0 ELSE floor(p_can_nang) * v_per_kg END;
END;
$function$;
REVOKE ALL ON FUNCTION public.phi_xe_tai_theo_khoi_luong(numeric) FROM PUBLIC, anon, authenticated;

DO $migration$
DECLARE
  v_oid oid := to_regprocedure('public.tao_don_hang_khach_hang(text,text,text,text,text,text,numeric,numeric,numeric,numeric,numeric,double precision,double precision,double precision,double precision,text,text)');
  v_definition text;
  v_truck_pattern constant text := 'v_phi_van_chuyen[[:space:]]*:=[[:space:]]*30000[[:space:]]*;';
  v_insert_pattern constant text := 'RETURNING[[:space:]]+dh[.][*][[:space:]]+INTO[[:space:]]+v_don[[:space:]]*;';
BEGIN
  IF v_oid IS NULL THEN RAISE EXCEPTION 'Thiếu hàm tạo đơn 17 tham số; chưa áp dụng thay đổi'; END IF;
  v_definition := pg_get_functiondef(v_oid);
  IF position('public.phi_xe_tai_theo_khoi_luong(p_can_nang)' IN v_definition) = 0 THEN
    IF regexp_count(v_definition, v_truck_pattern, 1, 'i') <> 1 THEN
      RAISE EXCEPTION 'Không nhận diện công thức phí xe tải; cần kiểm tra định nghĩa hàm tạo đơn';
    END IF;
    v_definition := regexp_replace(v_definition, v_truck_pattern,
      'v_phi_van_chuyen := public.phi_xe_tai_theo_khoi_luong(p_can_nang);', 'i');
  END IF;
  -- Canonical fee is the INSERT result, after any pricing trigger. Recheck
  -- the locked wallet before debit; insufficient balance rolls back the order.
  IF position('-- wallet_fee_matches_stored_order' IN v_definition) = 0 THEN
    IF regexp_count(v_definition, v_insert_pattern, 1, 'i') <> 1 THEN
      RAISE EXCEPTION 'Không nhận diện điểm lưu đơn; chưa thay đổi ví';
    END IF;
    v_definition := regexp_replace(v_definition, v_insert_pattern,
      $replacement$RETURNING dh.* INTO v_don;
    -- wallet_fee_matches_stored_order
    v_phi_van_chuyen := v_don.phi_van_chuyen;
    IF v_phi_van_chuyen IS NULL OR v_phi_van_chuyen < 0 THEN
      RAISE EXCEPTION 'Phí vận chuyển lưu trên đơn không hợp lệ';
    END IF;
    IF v_phuong_thuc = 'VI' THEN
      SELECT wallet.so_du INTO v_so_du FROM public.vi AS wallet
      WHERE wallet.id = v_vi_id FOR UPDATE;
      IF v_so_du IS NULL OR v_so_du < v_phi_van_chuyen THEN
        RAISE EXCEPTION 'Số dư ví không đủ. Cần %đ, hiện có %đ', ROUND(v_phi_van_chuyen), ROUND(v_so_du);
      END IF;
    END IF;$replacement$, 'i');
  END IF;
  EXECUTE v_definition;
END;
$migration$;
NOTIFY pgrst, 'reload schema';
COMMIT;
