-- Disposable local fixture after return_via_local_hub_assertions and migration 000022.
DO $tests$
DECLARE
  before_receipts bigint;
BEGIN
  UPDATE public.nhan_vien SET kho_hang_id=1 WHERE id=1;
  INSERT INTO public.chuyen_xe VALUES(80,'TEST-REPEAT-NORMAL','CHO_KHOI_HANH',now());
  INSERT INTO public.chuyen_xe_chang VALUES(801,80,1,2,1,'CHO_KHOI_HANH');
  INSERT INTO public.don_hang(id,ma_van_don,kho_hien_tai_id,kho_dich_id,trang_thai)
    VALUES(21,'TEST-REPEAT-NORMAL',1,2,'DEN_KHO_TRUNG_CHUYEN');
  INSERT INTO public.chi_tiet_chuyen_xe(chuyen_xe_id,don_hang_id,chuyen_xe_chang_id,
    trang_thai,da_quet_nhap_kho) VALUES(80,21,801,'DA_XEP_HANG',false);
  SELECT count(*) INTO before_receipts FROM public.quet_nhap_kho_chang;
  BEGIN
    PERFORM public.nhan_vien_kho_quet_kien_tu_dong(80,'TEST-REPEAT-NORMAL');
    RAISE EXCEPTION 'TEST FAILED: normal repeat scan accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE 'Kiện hàng: đã được xếp lên chuyến xe này.%' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.nhan_vien_kho_quet_kien_tu_dong(60,'TEST-RETURN-LOCAL');
    RAISE EXCEPTION 'TEST FAILED: return repeat scan accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE 'Đơn hoàn: đã được xếp lên chuyến xe này.%' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.nhan_vien_kho_quet_kien_tu_dong(30,'TEST-RETURN-LOCAL');
    RAISE EXCEPTION 'TEST FAILED: repeated inbound scan accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE 'Đơn hoàn: đã được ghi nhận dỡ trên chuyến này,%' THEN RAISE; END IF;
  END;
  UPDATE public.nhan_vien SET kho_hang_id=3 WHERE id=1;
  BEGIN
    PERFORM public.nhan_vien_kho_quet_kien_tu_dong(50,'TEST-RETURN-DIRECT');
    RAISE EXCEPTION 'TEST FAILED: inbound before arrival was accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE 'Kiện đã dỡ hoặc xe chưa đến đúng kho dỡ kiện hoàn%' THEN RAISE; END IF;
  END;
  IF (SELECT count(*) FROM public.quet_nhap_kho_chang)<>before_receipts THEN
    RAISE EXCEPTION 'TEST FAILED: rejected scans changed receipt count';
  END IF;
  UPDATE public.chuyen_xe SET trang_thai='DA_DEN' WHERE id=50;
  UPDATE public.chuyen_xe_chang SET trang_thai='DA_DEN' WHERE id=501;
  UPDATE public.chi_tiet_chuyen_xe SET trang_thai='DANG_VAN_CHUYEN'
    WHERE chuyen_xe_id=50 AND don_hang_id=12;
  PERFORM public.nhan_vien_kho_quet_kien_tu_dong(50,'TEST-RETURN-DIRECT');
  IF NOT EXISTS (SELECT 1 FROM public.quet_nhap_kho_chang
    WHERE chuyen_xe_chang_id=501 AND don_hang_id=12) THEN
    RAISE EXCEPTION 'TEST FAILED: legitimate arrival scan stopped working';
  END IF;
  RAISE NOTICE 'PASS: normal and return duplicates classified, repeated inbound blocked, arrival guard retained, legitimate inbound accepted';
END;
$tests$;
