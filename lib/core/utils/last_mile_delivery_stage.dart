bool matchesLastMileDeliveryStage(Map<String, dynamic> order, {required bool delivering}) =>
    delivering
        ? order['trang_thai'] == 'DANG_GIAO_HANG'
        : const {'DEN_KHO_DICH', 'GIAO_CHO_SHIPPER'}.contains(order['trang_thai']);
