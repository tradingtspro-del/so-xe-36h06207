# Sổ Xe 36H-062.07

Ứng dụng Android theo dõi chi phí xe của Công ty TNHH Vận tải Hải Oanh. Dữ liệu được lưu trên thiết bị bằng SQLite, không cần tài khoản hay kết nối mạng. Có sẵn dữ liệu tháng 11/2026 đến ngày 19/11 và bốn tuyến mẫu; dữ liệu mẫu chỉ được tạo khi cài mới.

## Sử dụng

- Ứng dụng mở tháng hiện tại. Chọn kỳ khác bằng nút tháng ở góc trên; bản ghi được tổng hợp theo ngày đã nhập. Chạm vào bản ghi để sửa; dùng nút thùng rác để xóa.
- Mục I.1 là tiền công ty chuyển khoản cây xăng, tách biệt với tiền mặt ứng lái xe tại mục I.2. Mục II không ghi tiền dầu.
- Khi thêm chuyến, chọn tuyến mẫu để điền chi phí và số km thường dùng (nếu đã lưu), hoặc nhập tuyến mới. Các khoản đã lưu ở chuyến không thay đổi khi sửa tuyến mẫu. Số tiền và số trạm nhập bằng số nguyên không có dấu phân cách. Giá dầu tự lấy từ lần đổ gần nhất **trước** ngày chạy, kể cả khi có đổ dầu cùng ngày; nếu chưa có phải nhập tay. Có thể sửa giá đã gợi ý.
- Giá 29.260 đ/lít của chuyến mẫu ngày 07/11 là giá lịch sử theo số liệu được cung cấp, khác giá 29.440 đ/lít của lần đổ ngày 05/11. Giá này được giữ nguyên để khớp chứng từ mẫu, không phải kết quả tra giá tự động.
- Nhập nhanh bằng chữ là bộ nhận diện theo từ khóa chạy trên thiết bị, không phải mô hình AI tự huấn luyện. Nó có thể bỏ sót hoặc hiểu sai, chỉ đưa ra gợi ý và không tự lưu; cần kiểm tra từng khoản, ngày, tuyến, số km, người trả dầu và số tiền trước khi xác nhận. Số lít thực đổ có thể lưu riêng, không dùng thay cho dầu định mức chuyến. Nếu không nhận diện được hãy nhập trong mục tương ứng.
- Số dư tháng trước không được tự chuyển. Ở phần đối chiếu có thể xác nhận chuyển số dư tiền mặt sang tháng hiện tại hoặc bỏ chuyển; nếu sau đó sửa tháng trước, phải chuyển lại để cập nhật.
- Tổng quan cho phép tạo PDF A4 cả tháng hoặc đến ngày chọn rồi chia sẻ qua Android, hoặc chia sẻ tệp JSON sao lưu toàn bộ dữ liệu. Báo cáo nhiều dữ liệu tự chia trang. Phông Roboto được đóng gói để xuất PDF ngoại tuyến; mở bảng giá Petrolimex cần mạng. Việc khôi phục từ JSON chưa được hỗ trợ.
- Tệp JSON chứa dữ liệu vận hành, cần lưu và chia sẻ cẩn thận.

## Biên dịch

Workflow `.github/workflows/build_apk.yml` chạy khi push hoặc chạy thủ công trên GitHub Actions. Workflow tạo phần Android bằng Flutter stable, chạy các kiểm thử trong `test/quick_entry_test.dart`, `test/period_test.dart` và `test/report_test.dart`, thiết lập mã ứng dụng `com.haioanh.truck36h06207`, sau đó đăng artifact `SoXe-36H06207-APK` chứa `app-release.apk`. APK dùng cấu hình ký mặc định do Flutter tạo (khóa debug), phù hợp cài thử, không phải khóa phát hành để đăng cửa hàng.

Phông Roboto trong `google_fonts/` lấy từ dự án [googlefonts/roboto](https://github.com/googlefonts/roboto), giấy phép trong `google_fonts/LICENSE`.
