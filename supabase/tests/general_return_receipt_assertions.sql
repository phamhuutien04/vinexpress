-- Use the real initial-handoff and return-trip functions on disposable fixtures.
DO $tests$
BEGIN
  UPDATE public.nhan_vien SET kho_hang_id=1 WHERE id=1;
  IF public.nhan_vien_kho_nhap_kien('TEST-ARRIVING-RETURN')<>'DA_NHAP_KHO' THEN
    RAISE EXCEPTION 'TEST FAILED: general scan did not dispatch to return-trip receipt';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.don_hang WHERE id=31 AND kho_hien_tai_id=1
      AND trang_thai='GIAO_HANG_THAT_BAI')
    OR NOT EXISTS (SELECT 1 FROM public.quet_nhap_kho_chang
      WHERE don_hang_id=31 AND chuyen_xe_chang_id=901) THEN
    RAISE EXCEPTION 'TEST FAILED: general scan failed to record actual hub receipt';
  END IF;
  BEGIN
    PERFORM public.nhan_vien_kho_nhap_kien('TEST-ARRIVING-RETURN');
    RAISE EXCEPTION 'TEST FAILED: duplicate general receipt accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE 'Đơn hoàn: kho đã nhận kiện từ xe,%' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.nhan_vien_kho_nhap_kien('TEST-RETURN-NOT-ARRIVED');
    RAISE EXCEPTION 'TEST FAILED: return received before arrival';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE 'Đơn hoàn: xe chưa đến đúng kho dỡ của bạn.%' THEN RAISE; END IF;
  END;
  UPDATE public.nhan_vien SET kho_hang_id=2 WHERE id=1;
  IF public.nhan_vien_kho_nhap_kien('TEST-FIRST-HANDOFF')<>'DA_NHAN_KHO' THEN
    RAISE EXCEPTION 'TEST FAILED: initial employee handoff stopped working';
  END IF;
  IF public.nhan_vien_kho_nhap_kien('TEST-NORMAL-RECEIVE')<>'NORMAL_UNCHANGED' THEN
    RAISE EXCEPTION 'TEST FAILED: ordinary receipt routing was replaced';
  END IF;
  RAISE NOTICE 'PASS: hub return receipt, duplicate protection, arrival guard, initial handoff, ordinary routing';
END;
$tests$;
