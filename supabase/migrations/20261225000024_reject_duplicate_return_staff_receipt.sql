-- A repeat scan is not a new receipt. Keep the proof/completion branch intact.
BEGIN;
DO $migration$
DECLARE
  v_definition text;
  v_old text := E'IF p_minh_chung IS NULL THEN\n    IF g.nhan_vien_id IS NULL THEN';
  v_new text := E'IF p_minh_chung IS NULL THEN\n    IF g.nhan_vien_id IS NOT NULL THEN\n      RAISE EXCEPTION ''Đơn hoàn đã được bạn nhận trước đó. Xem trong Đang giao hoàn, không cần quét lại.'';\n    END IF;\n    IF g.nhan_vien_id IS NULL THEN';
BEGIN
  SELECT pg_get_functiondef(
    'public.nhan_vien_giao_hoan_nguoi_gui(text,text,double precision,double precision)'::regprocedure
  ) INTO v_definition;
  v_definition := replace(v_definition, E'\r\n', E'\n');
  IF position(v_old IN v_definition)=0 THEN
    RAISE EXCEPTION 'Không tìm thấy nhánh nhận kiện hoàn cần cập nhật; dừng để giữ nguyên nghiệp vụ hiện tại';
  END IF;
  EXECUTE replace(v_definition,v_old,v_new);
END;
$migration$;
NOTIFY pgrst,'reload schema';
COMMIT;
