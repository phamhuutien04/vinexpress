-- Snapshot migration_repeat_snapshot must be created before rerunning 25/26.
DO $tests$
DECLARE v_digest text; v_count bigint; v_points integer;
BEGIN
  IF current_database()<>'violation_audit_test' THEN RAISE EXCEPTION 'Wrong test database'; END IF;
  SELECT md5(string_agg(to_jsonb(v)::text,',' ORDER BY id)),count(*) INTO v_digest,v_count FROM vi_pham v;
  IF NOT EXISTS(SELECT 1 FROM migration_repeat_snapshot WHERE digest=v_digest AND total=v_count) THEN
    RAISE EXCEPTION 'TEST FAILED: repeated migration changed violation history';
  END IF;
  IF EXISTS(SELECT 1 FROM nhan_vien n WHERE n.diem_vi_pham<>public.tinh_diem_vi_pham_hien_tai(n.id)) THEN
    RAISE EXCEPTION 'TEST FAILED: score changed or no-negative-credit rule lost';
  END IF;
  SELECT diem_vi_pham INTO v_points FROM nhan_vien WHERE id=4;
  BEGIN
    INSERT INTO vi_pham(nhan_vien_id,don_hang_id,loai_vi_pham,so_diem,ly_do)
      VALUES(4,20,'KHAC',1,'temporary rerun check');
    IF (SELECT diem_vi_pham FROM nhan_vien WHERE id=4)<>v_points+1 THEN
      RAISE EXCEPTION 'TEST FAILED: migration 25 downgraded the migration-26 rule';
    END IF;
    RAISE EXCEPTION USING ERRCODE='ZX001',MESSAGE='Roll back the temporary test row';
  EXCEPTION WHEN SQLSTATE 'ZX001' THEN NULL;
  END;
  RAISE NOTICE 'PASS: repeated 25/26 preserve history, audit data, totals and no-negative-credit behavior';
END;
$tests$;
