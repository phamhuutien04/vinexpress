-- Run on the disposable fixture AFTER installing the real loading function
-- and migration 20261225000019. Any failed assertion aborts psql with ON_ERROR_STOP.
DO $tests$
BEGIN
  BEGIN
    PERFORM public.nhan_vien_kho_quet_kien_chuyen(10,'TEST-OFF-ROUTE','XEP_LEN_XE');
    RAISE EXCEPTION 'TEST FAILED: parcel destined for Hoan Kiem was accepted onto Tu Liem trip';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE 'Kho đích của kiện không nằm trên tuyến xe này.%' THEN RAISE; END IF;
  END;
  IF EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe WHERE don_hang_id=1)
    OR EXISTS (SELECT 1 FROM public.nhat_ky_don_hang WHERE don_hang_id=1) THEN
    RAISE EXCEPTION 'TEST FAILED: rejected load left cargo or journal mutations';
  END IF;
  IF (SELECT trang_thai FROM public.chuyen_xe WHERE id=10)<>'CHO_KHOI_HANH' THEN
    RAISE EXCEPTION 'TEST FAILED: rejected load changed trip status';
  END IF;
  PERFORM public.nhan_vien_kho_quet_kien_chuyen(10,'TEST-CORRECT-ROUTE','XEP_LEN_XE');
  IF NOT EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe
    WHERE chuyen_xe_id=10 AND don_hang_id=2 AND chuyen_xe_chang_id=101) THEN
    RAISE EXCEPTION 'TEST FAILED: valid destination was not assigned correctly';
  END IF;
  PERFORM public.nhan_vien_kho_quet_kien_chuyen(20,'TEST-LATER-STOP','XEP_LEN_XE');
  IF NOT EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe
    WHERE chuyen_xe_id=20 AND don_hang_id=3 AND chuyen_xe_chang_id=202) THEN
    RAISE EXCEPTION 'TEST FAILED: parcel for a later stop did not keep its unload leg';
  END IF;
  UPDATE public.chuyen_xe_chang SET trang_thai='DA_DEN' WHERE id=201;
  BEGIN
    PERFORM public.nhan_vien_kho_quet_kien_chuyen(20,'TEST-AFTER-ARRIVAL','XEP_LEN_XE');
    RAISE EXCEPTION 'TEST FAILED: loading from a departed stop was accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE 'Chuyến xe không có chặng chờ khởi hành từ kho của bạn%' THEN RAISE; END IF;
  END;
  RAISE NOTICE 'PASS: wrong route rejected atomically, correct route accepted, later stop preserved, departed stop rejected';
END;
$tests$;
