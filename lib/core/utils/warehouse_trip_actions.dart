/// Missing next-leg metadata is not permission to seal a completed journey.
bool canSealNextWarehouseLeg(Map<String, dynamic>? trip) =>
    trip != null &&
    trip['thao_tac'] == 'NHAP_KHO' &&
    ((trip['tong_so_chang'] as num?)?.toInt() ?? 0) > 1 &&
    trip['thu_tu_chuyen'] is num &&
    trip['thu_tu_chang_cuoi'] is num &&
    (trip['thu_tu_chuyen'] as num) < (trip['thu_tu_chang_cuoi'] as num) &&
    ((trip['so_kien_di_tiep'] as num?)?.toInt() ?? 0) > 0 &&
    trip['co_chang_tiep_theo'] == true &&
    trip['da_do_xong'] == true &&
    trip['da_niem_phong'] != true;
