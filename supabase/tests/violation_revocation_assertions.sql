-- Run after migration 25 on the disposable violation_audit_test database.
DO $tests$
DECLARE v_history jsonb;
BEGIN
  IF current_database()<>'violation_audit_test' THEN RAISE EXCEPTION 'Wrong test database'; END IF;
  INSERT INTO public.vi_pham(id,nhan_vien_id,don_hang_id,loai_vi_pham,so_diem,ly_do,nguoi_ghi_nhan_id) VALUES
    (1,2,1,'KHAC',8,'original eight-point reason',1),
    (2,2,1,'KHAC',3,'original three-point reason',1),
    (3,2,1,'THUONG_5_SAO',-1,'original bonus reason',1),
    (4,3,1,'KHAC',2,'other employee',1);
  IF (SELECT diem_vi_pham FROM nhan_vien WHERE id=2)<>10 THEN RAISE EXCEPTION 'TEST FAILED: original total'; END IF;
  PERFORM set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
  BEGIN
    PERFORM public.admin_go_diem_vi_pham(2,'unauthorized');
    RAISE EXCEPTION 'TEST FAILED: employee revoked points';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'Chỉ ADMIN%' THEN RAISE; END IF;
  END;
  PERFORM set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
  BEGIN
    PERFORM public.admin_go_diem_vi_pham(2,'   ');
    RAISE EXCEPTION 'TEST FAILED: missing reason accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'Vui lòng nhập lý do%' THEN RAISE; END IF;
  END;
  PERFORM public.admin_go_diem_vi_pham(2,'  Khiếu nại được chấp nhận  ');
  IF (SELECT count(*) FROM vi_pham)<>4 THEN RAISE EXCEPTION 'TEST FAILED: history deleted'; END IF;
  IF NOT EXISTS(SELECT 1 FROM vi_pham WHERE id=2 AND da_go AND so_diem=3
    AND ly_do='original three-point reason' AND nguoi_go_id=1 AND nguoi_go_ten='Test Admin'
    AND ngay_go IS NOT NULL AND ly_do_go='Khiếu nại được chấp nhận') THEN
    RAISE EXCEPTION 'TEST FAILED: original fields or audit data missing';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM nhan_vien WHERE id=2 AND diem_vi_pham=7 AND trang_thai='TAM_KHOA') THEN
    RAISE EXCEPTION 'TEST FAILED: active points incorrect or account unlocked';
  END IF;
  BEGIN
    PERFORM public.admin_go_diem_vi_pham(2,'second revoke');
    RAISE EXCEPTION 'TEST FAILED: duplicate revoke accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'Điểm vi phạm này đã được gỡ%' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.admin_go_diem_vi_pham(3,'bonus revoke');
    RAISE EXCEPTION 'TEST FAILED: bonus revoked';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'Không thể gỡ bản ghi điểm thưởng%' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.admin_xoa_vi_pham(1);
    RAISE EXCEPTION 'TEST FAILED: legacy hard delete permitted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'Vui lòng cập nhật ứng dụng%' THEN RAISE; END IF;
  END;
  IF (SELECT count(*) FROM public.admin_danh_sach_vi_pham_v2(2))<>3 THEN RAISE EXCEPTION 'TEST FAILED: admin audit list'; END IF;
  IF (SELECT count(*) FROM public.admin_danh_sach_vi_pham(2))<>2 THEN RAISE EXCEPTION 'TEST FAILED: legacy active list'; END IF;
  IF has_function_privilege('anon','public.admin_go_diem_vi_pham(bigint,text)','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAILED: anonymous execute';
  END IF;
  EXECUTE 'SET LOCAL ROLE authenticated';
  BEGIN
    DELETE FROM public.vi_pham WHERE id=1;
    RAISE EXCEPTION 'TEST FAILED: direct delete allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  EXECUTE 'RESET ROLE';
  PERFORM set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
  v_history := public.lich_su_vi_pham_cua_toi();
  IF (v_history->>'diem_vi_pham')::integer<>7 OR jsonb_array_length(v_history->'danh_sach')<>3
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_history->'danh_sach') e
      WHERE e->>'id'='2' AND (e->>'da_go')::boolean AND e->>'nguoi_go'='Test Admin') THEN
    RAISE EXCEPTION 'TEST FAILED: employee audit history or privacy';
  END IF;
  RAISE NOTICE 'PASS: authorization, mandatory reason, retained history, audit, total, repeat guard, bonus, legacy delete, lists, privileges';
END;
$tests$;
