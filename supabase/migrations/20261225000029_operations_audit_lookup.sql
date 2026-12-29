-- Read-only audit lookup over existing records. No event/history is rewritten.
BEGIN;
CREATE OR REPLACE FUNCTION public.tra_cuu_thao_tac_kho(
  p_kho_id bigint DEFAULT NULL,
  p_tu timestamptz DEFAULT NULL,
  p_den timestamptz DEFAULT NULL,
  p_loai text DEFAULT NULL,
  p_tu_khoa text DEFAULT NULL,
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public
AS $function$
DECLARE
  v_role text;
  v_limit integer := greatest(1, least(coalesce(p_limit, 50), 100));
  v_offset integer := greatest(0, coalesce(p_offset, 0));
  v_query text := lower(left(trim(coalesce(p_tu_khoa, '')), 200));
  v_kind text := nullif(upper(trim(coalesce(p_loai, ''))), '');
  v_result jsonb;
BEGIN
  SELECT nv.vai_tro INTO v_role FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid() AND nv.trang_thai = 'HOAT_DONG'
    AND nv.trang_thai_duyet = 'DA_DUYET';
  IF v_role IS NULL OR v_role NOT IN ('ADMIN', 'QUAN_LY_KHO') THEN
    RAISE EXCEPTION 'Chỉ admin hoặc quản lý kho được tra cứu thao tác';
  END IF;
  IF v_role = 'QUAN_LY_KHO' AND (p_kho_id IS NULL OR NOT coalesce(public.quan_ly_kho_duoc_quan_ly(p_kho_id), false)) THEN
    RAISE EXCEPTION 'Kho không thuộc phạm vi quản lý';
  END IF;
  IF p_tu IS NOT NULL AND p_den IS NOT NULL AND p_tu >= p_den THEN
    RAISE EXCEPTION 'Khoảng thời gian không hợp lệ';
  END IF;
  IF v_kind IS NOT NULL AND v_kind NOT IN ('NIEM_PHONG', 'MO_NIEM_PHONG',
      'NHAP_KHO', 'XEP_LEN_XE', 'DO_XE', 'GO_KIEN', 'NHAN_HOAN', 'QUET_KIEN') THEN
    RAISE EXCEPTION 'Loại thao tác không hợp lệ';
  END IF;

  WITH events AS (
    SELECT 'nk-' || nk.id::text AS event_id,
      CASE WHEN nk.hanh_dong ILIKE '%gỡ kiện%' THEN 'GO_KIEN'
        WHEN nk.hanh_dong ILIKE '%xếp kiện%' THEN 'XEP_LEN_XE'
        WHEN nk.hanh_dong ILIKE '%dỡ kiện%' THEN 'DO_XE'
        WHEN nk.hanh_dong ILIKE '%nhận kiện%hoàn%' OR nk.hanh_dong ILIKE '%nhận kiện giao thất bại%' THEN 'NHAN_HOAN'
        WHEN nk.hanh_dong ILIKE '%nhập kiện%' OR nk.hanh_dong ILIKE '%nhập kho%' THEN 'NHAP_KHO'
        ELSE 'QUET_KIEN' END::text AS loai,
      nk.hanh_dong::text AS hanh_dong, nk.thoi_gian,
      nk.nhan_vien_id, nv.ho_ten::text AS ten_nhan_vien, nv.vai_tro::text AS vai_tro,
      nk.kho_id, k.ten_kho::text AS ten_kho,
      dh.ma_van_don::text AS ma_van_don,
      cx.ma_chuyen::text AS ma_chuyen, x.bien_so_xe::text AS bien_so_xe,
      NULL::text AS ma_niem_phong, NULL::integer AS thu_tu_chang,
      nk.ghi_chu::text AS ghi_chu
    FROM public.nhat_ky_don_hang nk
    LEFT JOIN public.nhan_vien nv ON nv.id = nk.nhan_vien_id
    LEFT JOIN public.kho_hang k ON k.id = nk.kho_id
    LEFT JOIN public.don_hang dh ON dh.id = nk.don_hang_id
    -- Historical notes may carry a trip code. Never attach the parcel's
    -- latest trip to an older scan: that would attribute the event wrongly.
    LEFT JOIN public.chuyen_xe cx ON cx.ma_chuyen = substring(upper(coalesce(nk.ghi_chu, '')) from '\mCX[[:alnum:]]+\M')
    LEFT JOIN public.xe x ON x.id = cx.xe_id
    WHERE nk.kho_id IS NOT NULL AND (
      nk.hanh_dong ILIKE '%quét%' OR nk.hanh_dong ILIKE '%xếp kiện%'
      OR nk.hanh_dong ILIKE '%dỡ kiện%' OR nk.hanh_dong ILIKE '%gỡ kiện%'
      OR nk.hanh_dong ILIKE '%nhận kiện%hoàn%'
      OR nk.hanh_dong ILIKE '%nhận kiện giao thất bại%')

    UNION ALL
    SELECT 'qn-' || qn.id::text, 'DO_XE', 'Quét dỡ kiện từ xe', qn.quet_luc,
      qn.nhan_vien_id, nv.ho_ten::text, nv.vai_tro::text,
      qn.kho_hang_id, k.ten_kho::text, dh.ma_van_don::text,
      cx.ma_chuyen::text, x.bien_so_xe::text, NULL::text,
      c.thu_tu_chuyen::integer, NULL::text
    FROM public.quet_nhap_kho_chang qn
    JOIN public.chuyen_xe_chang c ON c.id = qn.chuyen_xe_chang_id
    JOIN public.chuyen_xe cx ON cx.id = c.chuyen_xe_id
    LEFT JOIN public.xe x ON x.id = cx.xe_id
    LEFT JOIN public.nhan_vien nv ON nv.id = qn.nhan_vien_id
    LEFT JOIN public.kho_hang k ON k.id = qn.kho_hang_id
    LEFT JOIN public.don_hang dh ON dh.id = qn.don_hang_id
    -- Prefer the structured per-leg scan over the corresponding journal row.
    -- The journal rows are excluded below when this same event is present.

    UNION ALL
    SELECT 'seal-' || np.id::text, 'NIEM_PHONG', 'Niêm phong xe', np.thoi_gian_niem_phong,
      np.nguoi_niem_phong_id, nv.ho_ten::text, nv.vai_tro::text,
      np.kho_niem_phong_id, k.ten_kho::text, NULL::text,
      cx.ma_chuyen::text, x.bien_so_xe::text, np.ma_niem_phong::text, NULL::integer, NULL::text
    FROM public.niem_phong_xe np
    JOIN public.chuyen_xe cx ON cx.id = np.chuyen_xe_id
    LEFT JOIN public.xe x ON x.id = cx.xe_id
    LEFT JOIN public.nhan_vien nv ON nv.id = np.nguoi_niem_phong_id
    LEFT JOIN public.kho_hang k ON k.id = np.kho_niem_phong_id

    UNION ALL
    SELECT 'unseal-' || np.id::text, 'MO_NIEM_PHONG', 'Mở niêm phong xe', np.thoi_gian_mo,
      np.nguoi_mo_id, nv.ho_ten::text, nv.vai_tro::text,
      np.kho_mo_niem_phong_id, k.ten_kho::text, NULL::text,
      cx.ma_chuyen::text, x.bien_so_xe::text, np.ma_niem_phong::text, NULL::integer, NULL::text
    FROM public.niem_phong_xe np
    JOIN public.chuyen_xe cx ON cx.id = np.chuyen_xe_id
    LEFT JOIN public.xe x ON x.id = cx.xe_id
    LEFT JOIN public.nhan_vien nv ON nv.id = np.nguoi_mo_id
    LEFT JOIN public.kho_hang k ON k.id = np.kho_mo_niem_phong_id
    WHERE np.thoi_gian_mo IS NOT NULL
  ), deduplicated AS (
    SELECT e.* FROM events e
    WHERE NOT (e.loai = 'DO_XE' AND e.event_id LIKE 'nk-%' AND EXISTS (
      SELECT 1 FROM events q WHERE q.event_id LIKE 'qn-%'
        AND q.ma_van_don = e.ma_van_don AND q.kho_id = e.kho_id
        AND q.nhan_vien_id IS NOT DISTINCT FROM e.nhan_vien_id
        AND abs(extract(epoch FROM (q.thoi_gian - e.thoi_gian))) < 10
    ))
  ), page AS (
    SELECT e.* FROM deduplicated e
    WHERE (p_kho_id IS NULL OR e.kho_id = p_kho_id)
      AND (p_tu IS NULL OR e.thoi_gian >= p_tu)
      AND (p_den IS NULL OR e.thoi_gian < p_den)
      AND (v_kind IS NULL OR e.loai = v_kind)
      AND (v_query = '' OR position(v_query IN lower(concat_ws(' ',
        e.ten_nhan_vien, e.nhan_vien_id::text, e.ten_kho, e.ma_van_don,
        e.ma_chuyen, e.bien_so_xe, e.ma_niem_phong, e.hanh_dong, e.ghi_chu))) > 0)
    ORDER BY e.thoi_gian DESC, e.event_id DESC
    LIMIT v_limit + 1 OFFSET v_offset
  )
  SELECT jsonb_build_object(
    'items', coalesce((SELECT jsonb_agg(to_jsonb(r) ORDER BY r.thoi_gian DESC, r.event_id DESC)
      FROM (SELECT * FROM page ORDER BY thoi_gian DESC, event_id DESC LIMIT v_limit) r), '[]'::jsonb),
    'has_more', (SELECT count(*) > v_limit FROM page)
  ) INTO v_result;
  RETURN v_result;
END;
$function$;
REVOKE ALL ON FUNCTION public.tra_cuu_thao_tac_kho(bigint,timestamptz,timestamptz,text,text,integer,integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.tra_cuu_thao_tac_kho(bigint,timestamptz,timestamptz,text,text,integer,integer) TO authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
