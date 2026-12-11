# VinExpress – Design prompt (phong cách "Cubox")

Tài liệu này là chuẩn thiết kế chung cho toàn bộ ứng dụng (khách hàng, shipper,
tài xế vận chuyển, nhân viên kho, quản lý kho, admin). Mọi màn hình mới hoặc
sửa đổi phải bám theo các quy tắc dưới đây.

Cảm hứng: [Cubox – Package Delivery App Concept](https://www.figma.com/community/file/1507589034782889577/free-cubox-package-delivery-app-concept-ui-kit)
(chỉ tham khảo phong cách, không sao chép tài nguyên).

## Prompt

> Thiết kế ứng dụng giao nhận VinExpress theo phong cách thân thiện, vui mắt và
> rõ ràng. Màu chủ đạo tím‑xanh (indigo violet) trên nền trắng và xám lavender
> rất nhạt; màu nhấn vàng cam dùng cho kiện hàng, huy hiệu và điểm cần chú ý.
> Mỗi màn chính mở đầu bằng **khối header màu tím bo tròn đáy** chứa lời chào
> hoặc tiêu đề, kèm một **hình minh hoạ kiện hàng dạng khối (isometric)**.
> Nội dung bên dưới là các **thẻ trắng bo góc lớn** nổi nhẹ trên nền xám
> lavender. Chức năng nhanh hiển thị thành **hàng icon tròn** có nhãn ngắn.
> Thanh điều hướng dưới có **nút tròn nổi ở giữa** cho hành động chính.
> Form "Lấy hàng → Giao đến" dùng hai chấm màu nối bằng đường nét đứt.
> Trạng thái trống và màn chào dùng hình minh hoạ kiện hàng thay cho icon.
> Chữ đậm, ngắn gọn, không dùng emoji, không gradient cầu vồng, không hiệu ứng
> phát sáng.

## Bảng màu

| Vai trò | Sáng | Tối |
|---|---|---|
| Primary | `#5B4FE9` | `#9B93FF` |
| Primary đậm (header, nền thương hiệu) | `#3F33C7` / `#1E1A4D` | — |
| Primary container (nền nhạt, chip chọn) | `#ECEBFF` | `#2E2878` |
| Secondary (xanh dừa nhạt) | `#6D7CFF` | `#9CA8FF` |
| Accent (kiện hàng, huy hiệu) | `#FFB020` | `#FFC94D` |
| Nền trang | `#F4F4FB` | `#0F0E1A` |
| Bề mặt thẻ | `#FFFFFF` | `#17162A` |
| Viền | `#E6E5F2` | `#2E2B4A` |
| Thành công / Cảnh báo / Lỗi | `#16A34A` / `#F59E0B` / `#DC2626` | |

## Hình khối

- Bo góc: nút & ô nhập 14, thẻ 20, header & bottom sheet 28.
- Thẻ: nền trắng, viền 1px `#E6E5F2`, bóng rất nhẹ.
- Nút chính: màu primary đặc, cao 52, chữ đậm.
- Icon chức năng: vòng tròn 52px nền primary container, icon primary.

## Thành phần dùng chung

- `BrandHeader` – khối header tím bo tròn đáy.
- `ParcelIllustration` – minh hoạ kiện hàng isometric (vẽ bằng code).
- `QuickAction` – icon tròn + nhãn.
- Bottom nav có nút giữa nổi (khách hàng).
