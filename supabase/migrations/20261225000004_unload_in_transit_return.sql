-- The driver changes the cargo status on departure. Accept that status
-- on arrival too, without bypassing the existing warehouse/leg checks.
DO $migration$
DECLARE
  v_definition text := pg_get_functiondef(
    'public.nhan_vien_kho_quet_kien_tu_dong(bigint,text)'::regprocedure
  );
  v_old text := 't.trang_thai IS DISTINCT FROM ''DA_XEP_HANG'' OR NOT FOUND';
  v_new text := '(t.trang_thai IS NULL OR t.trang_thai NOT IN (''DA_XEP_HANG'', ''DANG_VAN_CHUYEN'')) OR NOT FOUND';
BEGIN
  IF strpos(v_definition, v_new) > 0 THEN RETURN; END IF;
  IF strpos(v_definition, v_old) = 0 THEN
    RAISE EXCEPTION 'Không tìm thấy điều kiện dỡ kiện hoàn cần cập nhật';
  END IF;
  v_definition := replace(v_definition, v_old, v_new);
  v_definition := replace(v_definition,
    'WHERE don_hang_id=d.id AND trang_thai=''DA_XEP_HANG''',
    'WHERE don_hang_id=d.id AND trang_thai IN (''DA_XEP_HANG'', ''DANG_VAN_CHUYEN'')');
  EXECUTE v_definition;
END;
$migration$;
NOTIFY pgrst, 'reload schema';
