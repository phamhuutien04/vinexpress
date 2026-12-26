-- Only change the unsafe fallback. Preserve the deployed authentication,
-- warehouse, seal, return-flow and journal logic; never rewrite existing cargo.
DO $migration$
DECLARE
  v_function record;
  v_definition text;
  v_new text;
  v_checked integer := 0;
  v_pattern text := $pattern$IF NOT FOUND THEN[[:space:]]+SELECT c_cuoi[.][*] INTO v_chang_do[[:space:]]+FROM public[.]chuyen_xe_chang c_cuoi[[:space:]]+WHERE c_cuoi[.]chuyen_xe_id = p_chuyen_xe_id[[:space:]]+AND c_cuoi[.]thu_tu_chuyen >= v_chang[.]thu_tu_chuyen[[:space:]]+AND c_cuoi[.]trang_thai = 'CHO_KHOI_HANH'[[:space:]]+ORDER BY c_cuoi[.]thu_tu_chuyen DESC[[:space:]]+LIMIT 1;[[:space:]]+END IF;[[:space:]]+IF v_chang_do[.]id IS NULL THEN[[:space:]]+v_chang_do := v_chang;[[:space:]]+END IF;$pattern$;
  v_replacement text := $replacement$IF NOT FOUND THEN
      RAISE EXCEPTION 'Kho đích của kiện không nằm trên tuyến xe này. Không thể xếp lên xe.';
    END IF;$replacement$;
BEGIN
  FOR v_function IN
    SELECT p.oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.prokind='f'
      AND p.proname IN ('nhan_vien_kho_quet_kien_chuyen','quet_kien_chuyen_chieu_giao')
      AND p.pronargs=3
  LOOP
    v_definition := pg_get_functiondef(v_function.oid);
    IF strpos(v_definition, 'SELECT c_do.* INTO v_chang_do') = 0 THEN CONTINUE; END IF;
    IF strpos(v_definition, 'Kho đích của kiện không nằm trên tuyến xe này. Không thể xếp lên xe.') > 0
      AND strpos(v_definition, 'SELECT c_cuoi.* INTO v_chang_do') = 0 THEN
      v_checked := v_checked+1;
      CONTINUE;
    END IF;
    v_new := regexp_replace(v_definition,v_pattern,v_replacement,'i');
    IF v_new=v_definition OR strpos(v_new,'SELECT c_cuoi.* INTO v_chang_do') > 0
      OR strpos(v_new,'v_chang_do := v_chang') > 0 THEN
      RAISE EXCEPTION 'Hàm quét hiện tại khác cấu trúc dự kiến. Chưa áp dụng bản vá; cần đối chiếu nội dung hàm.';
    END IF;
    EXECUTE v_new;
    v_checked := v_checked+1;
  END LOOP;
  IF v_checked=0 THEN
    RAISE EXCEPTION 'Không tìm thấy hàm xếp kiện phù hợp để vá. Không thay đổi dữ liệu.';
  END IF;
END;
$migration$;
NOTIFY pgrst,'reload schema';
