-- A return at a level-2 destination warehouse must first be able to travel
-- to THAT warehouse's own level-1 hub before joining the sender-bound route.
-- This is not permission to send a parcel to an arbitrary last stop.
DO $migration$
DECLARE
  v_definition text := pg_get_functiondef(
    'public.nhan_vien_kho_quet_kien_tu_dong(bigint,text)'::regprocedure);
  v_old text := 'AND c.kho_den_id<>nv.kho_hang_id AND c.kho_den_id IN (d.kho_gui_id,d.kho_trung_tam_gui_id)';
  v_new text := $replacement$AND c.kho_den_id<>nv.kho_hang_id
      AND (
        c.kho_den_id IN (
          d.kho_gui_id, d.kho_trung_tam_gui_id,
          (SELECT kg.kho_trung_tam_id FROM public.kho_hang kg
            WHERE kg.id=d.kho_gui_id AND kg.cap_kho=2)
        )
        OR (
          c.id=di.id
          AND EXISTS (
            SELECT 1 FROM public.kho_hang kho_hien_tai
            WHERE kho_hien_tai.id=nv.kho_hang_id AND kho_hien_tai.cap_kho=2
              AND kho_hien_tai.kho_trung_tam_id=c.kho_den_id
          )
        )
      )$replacement$;
BEGIN
  IF strpos(v_definition, 'FROM public.kho_hang kho_hien_tai') > 0 THEN RETURN; END IF;
  IF strpos(v_definition,v_old)=0 THEN
    RAISE EXCEPTION 'Hàm quét kiện hoàn khác cấu trúc dự kiến. Chưa thay đổi; cần đối chiếu hàm đang triển khai';
  END IF;
  EXECUTE replace(v_definition,v_old,v_new);
END;
$migration$;
NOTIFY pgrst,'reload schema';
