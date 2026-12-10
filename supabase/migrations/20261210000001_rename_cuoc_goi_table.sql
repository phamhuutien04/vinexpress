-- Đổi tên bảng cuoc_goi_noi_bo thành cuoc_goi cho gọn gàng, đồng bộ.

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'cuoc_goi_noi_bo'
  ) AND NOT EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'cuoc_goi'
  ) THEN
    ALTER TABLE public.cuoc_goi_noi_bo RENAME TO cuoc_goi;
  END IF;
END $$;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public' AND indexname = 'idx_cuoc_goi_noi_bo_nguoi_nhan'
  ) AND NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public' AND indexname = 'idx_cuoc_goi_nguoi_nhan'
  ) THEN
    ALTER INDEX public.idx_cuoc_goi_noi_bo_nguoi_nhan
      RENAME TO idx_cuoc_goi_nguoi_nhan;
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.cuoc_goi (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  don_hang_id BIGINT NOT NULL REFERENCES public.don_hang(id) ON DELETE CASCADE,
  nguoi_goi_auth_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  nguoi_nhan_auth_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  ten_nguoi_goi TEXT NOT NULL,
  trang_thai TEXT NOT NULL DEFAULT 'DANG_GOI'
    CHECK (trang_thai IN ('DANG_GOI', 'DA_NHAN', 'TU_CHOI', 'KET_THUC')),
  het_han_luc TIMESTAMPTZ NOT NULL DEFAULT now() + interval '45 seconds',
  ngay_tao TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_cuoc_goi_nguoi_nhan
  ON public.cuoc_goi(nguoi_nhan_auth_id, ngay_tao DESC);

ALTER TABLE public.cuoc_goi ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Nguoi tham gia xem cuoc goi cua minh" ON public.cuoc_goi;
CREATE POLICY "Nguoi tham gia xem cuoc goi cua minh"
  ON public.cuoc_goi FOR SELECT TO authenticated
  USING (auth.uid() = nguoi_goi_auth_id OR auth.uid() = nguoi_nhan_auth_id);

ALTER TABLE public.cuoc_goi REPLICA IDENTITY FULL;

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.cuoc_goi;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

NOTIFY pgrst, 'reload schema';
