-- Manual receipt of the misrouted parcel physically held at Tu Liem,
-- as confirmed by the operator. Keep the intended destination Hoan Kiem.
-- Run this whole file in SQL Editor. It does NOT finish the trip or alter fees.
BEGIN;
DO $repair$
DECLARE
  d public.don_hang%ROWTYPE;
  x public.chuyen_xe%ROWTYPE;
  c public.chuyen_xe_chang%ROWTYPE;
  v_kho_nhan text;
  v_kho_dich text;
BEGIN
  SELECT * INTO STRICT x FROM public.chuyen_xe
    WHERE ma_chuyen='CX261226151919FA50B' FOR UPDATE;
  SELECT * INTO STRICT d FROM public.don_hang
    WHERE ma_van_don='VEX96E42DC35679' FOR UPDATE;
  SELECT chang.* INTO STRICT c FROM public.chuyen_xe_chang chang
    JOIN public.chi_tiet_chuyen_xe ct ON ct.chuyen_xe_chang_id=chang.id
    WHERE ct.chuyen_xe_id=x.id AND ct.don_hang_id=d.id
      AND chang.chuyen_xe_id=x.id FOR UPDATE OF chang,ct;
  SELECT ten_kho INTO v_kho_nhan FROM public.kho_hang WHERE id=c.kho_den_id;
  SELECT ten_kho INTO v_kho_dich FROM public.kho_hang WHERE id=d.kho_dich_id;
  IF v_kho_nhan IS NULL OR v_kho_nhan NOT ILIKE '%Từ Liêm%'
    OR v_kho_dich IS NULL OR v_kho_dich NOT ILIKE '%Hoàn Kiếm%'
    OR c.kho_den_id=d.kho_dich_id THEN
    RAISE EXCEPTION 'Kho trên dữ liệu không khớp ca điều chỉnh Từ Liêm -> Hoàn Kiếm';
  END IF;
  IF d.trang_thai IS DISTINCT FROM 'DEN_KHO_DICH'
    OR d.kho_hien_tai_id IS DISTINCT FROM d.kho_dich_id
    OR x.trang_thai IS DISTINCT FROM 'DA_DEN'
    OR c.trang_thai IS DISTINCT FROM 'DA_DEN' THEN
    RAISE EXCEPTION 'Đơn hoặc chuyến đã thay đổi. Dừng để kiểm tra, không ghi đè dữ liệu mới';
  END IF;
  IF EXISTS (SELECT 1 FROM public.niem_phong_xe
    WHERE chuyen_xe_id=x.id AND trang_thai='DA_NIEM_PHONG') THEN
    RAISE EXCEPTION 'Phải mở niêm phong trước khi ghi nhận nhận kiện';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe
    WHERE chuyen_xe_id=x.id AND don_hang_id=d.id
      AND trang_thai IN ('DA_XEP_HANG','DANG_VAN_CHUYEN'))
    OR EXISTS (SELECT 1 FROM public.quet_nhap_kho_chang
      WHERE chuyen_xe_chang_id=c.id AND don_hang_id=d.id) THEN
    RAISE EXCEPTION 'Kiện không còn chờ dỡ trên chuyến này. Không áp dụng lại điều chỉnh';
  END IF;

  INSERT INTO public.quet_nhap_kho_chang(
    chuyen_xe_chang_id,don_hang_id,kho_hang_id,nhan_vien_id,quet_luc)
  VALUES(c.id,d.id,c.kho_den_id,NULL,now());
  UPDATE public.chi_tiet_chuyen_xe SET
    trang_thai='DA_DO_HANG',da_quet_nhap_kho=true,ngay_do_hang=now()
  WHERE chuyen_xe_id=x.id AND don_hang_id=d.id;
  UPDATE public.don_hang SET kho_hien_tai_id=c.kho_den_id,
    nhan_vien_hien_tai_id=NULL,trang_thai='DEN_KHO_TRUNG_CHUYEN',ngay_cap_nhat=now()
  WHERE id=d.id;
  INSERT INTO public.nhat_ky_don_hang(
    nhan_vien_id,don_hang_id,khach_hang_id,hanh_dong,trang_thai_cu,trang_thai_moi,kho_id,ghi_chu)
  VALUES(NULL,d.id,d.khach_hang_id,'Điều chỉnh nhận kiện đi nhầm tuyến',
    d.trang_thai,'DEN_KHO_TRUNG_CHUYEN',c.kho_den_id,
    'Điều chỉnh thủ công bằng SQL theo xác nhận kiện thực tế tại Từ Liêm; '
    'ghi nhận nhận kiện từ chuyến CX261226151919FA50B. Giữ nguyên kho đích Hoàn Kiếm, '
    'chờ xếp chuyến chuyển lại. Không phải lượt quét mã của nhân viên.');
END;
$repair$;
COMMIT;

SELECT d.ma_van_don,d.trang_thai,kh.ten_kho AS kho_hien_tai,kd.ten_kho AS kho_dich
FROM public.don_hang d
LEFT JOIN public.kho_hang kh ON kh.id=d.kho_hien_tai_id
LEFT JOIN public.kho_hang kd ON kd.id=d.kho_dich_id
WHERE d.ma_van_don='VEX96E42DC35679';
