-- VinExpress: hỗ trợ Google OAuth cho trigger Auth đang được dùng.
-- Google không cung cấp số điện thoại. Tài khoản khách Google được tạo với
-- số điện thoại rỗng; khách có thể bổ sung sau trong phần Tài khoản.

ALTER TABLE public.khach_hang
    ALTER COLUMN so_dien_thoai DROP NOT NULL;

CREATE OR REPLACE FUNCTION public.tao_ho_so_nguoi_dung()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_loai TEXT := UPPER(COALESCE(NEW.raw_user_meta_data->>'vai_tro', 'KHACH_HANG'));
  v_vai_tro TEXT;
  v_ten_khach TEXT := COALESCE(
    NULLIF(BTRIM(NEW.raw_user_meta_data->>'ho_ten'), ''),
    NULLIF(BTRIM(NEW.raw_user_meta_data->>'full_name'), ''),
    NULLIF(BTRIM(NEW.raw_user_meta_data->>'name'), ''),
    'Khách hàng'
  );
BEGIN
  IF NULLIF(BTRIM(NEW.email), '') IS NULL THEN
    RAISE EXCEPTION 'Email không hợp lệ';
  END IF;

  IF COALESCE((NEW.raw_user_meta_data->>'admin_tao_ho_so')::BOOLEAN, FALSE) THEN
    RETURN NEW;
  END IF;

  IF v_loai = 'NHAN_VIEN' THEN
    v_vai_tro := UPPER(COALESCE(NEW.raw_user_meta_data->>'vai_tro_nhan_vien', 'SHIPPER'));
    IF v_vai_tro NOT IN (
      'QUAN_LY_KHO', 'NHAN_VIEN_KHO', 'VAN_CHUYEN', 'SHIPPER', 'NHAN_VIEN_LAY_HANG', 'NHAN_VIEN_GIAO_HANG'
    ) THEN
      RAISE EXCEPTION 'Vai trò nhân viên không hợp lệ';
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.nhan_vien nv
      WHERE LOWER(BTRIM(nv.email)) = LOWER(BTRIM(NEW.email))
         OR REGEXP_REPLACE(COALESCE(nv.so_dien_thoai, ''), '[^0-9+]', '', 'g')
              = REGEXP_REPLACE(COALESCE(NEW.raw_user_meta_data->>'so_dien_thoai', ''), '[^0-9+]', '', 'g')
    ) THEN
      RAISE EXCEPTION 'Email hoặc số điện thoại nhân viên đã được đăng ký';
    END IF;

    INSERT INTO public.nhan_vien (
      auth_user_id, ho_ten, so_dien_thoai, email, mat_khau,
      vai_tro, trang_thai_duyet, trang_thai
    ) VALUES (
      NEW.id,
      COALESCE(NULLIF(BTRIM(NEW.raw_user_meta_data->>'ho_ten'), ''), 'Nhân viên'),
      COALESCE(NULLIF(BTRIM(NEW.raw_user_meta_data->>'so_dien_thoai'), ''), LEFT(REPLACE(NEW.id::TEXT, '-', ''), 20)),
      NEW.email, 'SUPABASE_AUTH', v_vai_tro, 'CHO_DUYET', 'HOAT_DONG'
    );
  ELSE
    UPDATE public.khach_hang
    SET auth_user_id = NEW.id
    WHERE LOWER(BTRIM(email)) = LOWER(BTRIM(NEW.email))
      AND auth_user_id IS NULL;

    IF NOT FOUND THEN
      INSERT INTO public.khach_hang (
        auth_user_id, ho_ten, so_dien_thoai, email, mat_khau, dia_chi, trang_thai
      ) VALUES (
        NEW.id,
        v_ten_khach,
        NULLIF(BTRIM(NEW.raw_user_meta_data->>'so_dien_thoai'), ''),
        NEW.email, 'SUPABASE_AUTH',
        NULLIF(BTRIM(NEW.raw_user_meta_data->>'dia_chi'), ''), 'HOAT_DONG'
      );
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
