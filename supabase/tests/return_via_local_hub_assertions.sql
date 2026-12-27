-- Run after loading the real return scanner and migrations 000004 and 000020.
DO $tests$
BEGIN
  PERFORM public.nhan_vien_kho_quet_kien_tu_dong(30,'TEST-RETURN-LOCAL');
  IF NOT EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe
    WHERE chuyen_xe_id=30 AND don_hang_id=10 AND chuyen_xe_chang_id=301 AND la_kien_hoan) THEN
    RAISE EXCEPTION 'TEST FAILED: return from level 2 to its own hub was rejected or assigned incorrectly';
  END IF;
  BEGIN
    PERFORM public.nhan_vien_kho_quet_kien_tu_dong(40,'TEST-RETURN-WRONG');
    RAISE EXCEPTION 'TEST FAILED: unrelated hub was accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM <> 'Tuyến xe không qua kho gửi hoặc kho trung tâm phía gửi' THEN RAISE; END IF;
  END;
  IF EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe WHERE don_hang_id=11) THEN
    RAISE EXCEPTION 'TEST FAILED: rejected return load mutated cargo';
  END IF;
  PERFORM public.nhan_vien_kho_quet_kien_tu_dong(50,'TEST-RETURN-DIRECT');
  IF NOT EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe
    WHERE chuyen_xe_id=50 AND don_hang_id=12 AND chuyen_xe_chang_id=501) THEN
    RAISE EXCEPTION 'TEST FAILED: direct sender-bound return route stopped working';
  END IF;
  UPDATE public.chi_tiet_chuyen_xe SET trang_thai='DANG_VAN_CHUYEN'
    WHERE chuyen_xe_id=30 AND don_hang_id=10;
  UPDATE public.chuyen_xe SET trang_thai='DA_DEN' WHERE id=30;
  UPDATE public.chuyen_xe_chang SET trang_thai='DA_DEN' WHERE id=301;
  UPDATE public.nhan_vien SET kho_hang_id=1 WHERE id=1;
  PERFORM public.nhan_vien_kho_quet_kien_tu_dong(30,'TEST-RETURN-LOCAL');
  IF NOT EXISTS (SELECT 1 FROM public.don_hang
    WHERE id=10 AND kho_hien_tai_id=1 AND trang_thai='GIAO_HANG_THAT_BAI') THEN
    RAISE EXCEPTION 'TEST FAILED: hub receipt changed return status or failed to record location';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.quet_nhap_kho_chang
    WHERE chuyen_xe_chang_id=301 AND don_hang_id=10) THEN
    RAISE EXCEPTION 'TEST FAILED: hub inbound scan was not recorded';
  END IF;
  INSERT INTO public.chuyen_xe VALUES(60,'TEST-RETURN-HUB-TO-SENDER','CHO_KHOI_HANH',now());
  INSERT INTO public.chuyen_xe_chang VALUES(601,60,1,3,1,'CHO_KHOI_HANH');
  PERFORM public.nhan_vien_kho_quet_kien_tu_dong(60,'TEST-RETURN-LOCAL');
  IF NOT EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe
    WHERE chuyen_xe_id=60 AND don_hang_id=10 AND chuyen_xe_chang_id=601 AND la_kien_hoan) THEN
    RAISE EXCEPTION 'TEST FAILED: return could not continue from local hub to sender hub';
  END IF;
  RAISE NOTICE 'PASS: local hub accepted, unrelated hub rejected, sender route preserved, in-transit return unloaded, onward sender transfer accepted';
END;
$tests$;
