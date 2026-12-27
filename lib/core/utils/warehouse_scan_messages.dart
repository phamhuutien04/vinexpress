String warehouseScanSuccessMessage(String result) => switch (result) {
  'DA_XEP_KIEN_HOAN' => 'Đơn hoàn • Đã xếp kiện lên xe để chuyển về người gửi',
  'DA_NHAP_KIEN_HOAN' => 'Đơn hoàn • Đã nhận kiện hoàn vào kho',
  'DA_XEP_HANG' => 'Đã xếp kiện lên xe',
  _ => 'Đã nhập kiện vào kho',
};

String warehouseScanErrorMessage(String message) => message ==
    'Tuyến xe không qua kho gửi hoặc kho trung tâm phía gửi'
        ? 'Đơn hoàn: xe không có chặng phù hợp về kho người gửi hoặc kho trung chuyển được phép.'
        : message;
