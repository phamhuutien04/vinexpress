DO $tests$
DECLARE v_first_penalty bigint;
BEGIN
  IF current_database()<>'violation_audit_test' THEN RAISE EXCEPTION 'Wrong test database'; END IF;
  INSERT INTO public.danh_gia VALUES(10,4,10,5,'at zero');
  IF EXISTS(SELECT 1 FROM vi_pham WHERE nhan_vien_id=4) OR
    (SELECT diem_vi_pham FROM nhan_vien WHERE id=4)<>0 THEN RAISE EXCEPTION 'TEST FAILED: zero score earned credit'; END IF;
  INSERT INTO public.danh_gia VALUES(11,4,11,1,'one penalty');
  IF (SELECT diem_vi_pham FROM nhan_vien WHERE id=4)<>1 THEN RAISE EXCEPTION 'TEST FAILED: one-star penalty'; END IF;
  SELECT id INTO v_first_penalty FROM vi_pham WHERE nhan_vien_id=4 AND don_hang_id=11;
  INSERT INTO public.danh_gia VALUES(12,4,12,5,'reduce existing point');
  INSERT INTO public.danh_gia VALUES(13,4,13,5,'already zero');
  IF (SELECT diem_vi_pham FROM nhan_vien WHERE id=4)<>0 OR
    (SELECT count(*) FROM vi_pham WHERE nhan_vien_id=4 AND so_diem<0)<>1 THEN
    RAISE EXCEPTION 'TEST FAILED: extra negative entry at zero';
  END IF;
  INSERT INTO public.danh_gia VALUES(14,4,14,1,'new penalty');
  UPDATE public.danh_gia SET diem_danh_gia=5 WHERE id=10;
  IF (SELECT diem_vi_pham FROM nhan_vien WHERE id=4)<>1 THEN RAISE EXCEPTION 'TEST FAILED: old zero-score rating redeemed later'; END IF;
  INSERT INTO public.danh_gia VALUES(15,4,15,5,'second valid reduction');
  PERFORM set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
  PERFORM public.admin_go_diem_vi_pham(v_first_penalty,'Revoke original penalty without deleting history');
  INSERT INTO public.danh_gia VALUES(16,4,16,1,'must not be offset by old negative ledger');
  IF (SELECT diem_vi_pham FROM nhan_vien WHERE id=4)<>1 THEN RAISE EXCEPTION 'TEST FAILED: old negative credit offset new penalty'; END IF;
  INSERT INTO public.danh_gia VALUES(17,4,15,5,'duplicate rating for same order');
  IF (SELECT diem_vi_pham FROM nhan_vien WHERE id=4)<>1 OR
    (SELECT count(*) FROM vi_pham WHERE nhan_vien_id=4 AND loai_vi_pham='THUONG_5_SAO')<>2 THEN
    RAISE EXCEPTION 'TEST FAILED: duplicate five-star reduction';
  END IF;
  RAISE NOTICE 'PASS: zero unchanged, 1-to-0 reduction, no extra negative entries, no banked credit, duplicate protection, retained audit';
END;
$tests$;
