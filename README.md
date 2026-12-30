# machine-yt-vps-fix

Script khắc phục lỗi YouTube trên một số VPS Linux: video phát bình thường rồi dừng quanh **giây 43–45** với thông báo “Something went wrong” / “Đã xảy ra lỗi”.

Trường hợp được hỗ trợ có mã trong **Copy debug info** của player:

```text
ump.spsrejectfailure
HTML5_SPS_UMP_STATUS_REJECTED
```

Trên VPS đã kiểm thử, lỗi xuất hiện ở `Etc/UTC`. Đổi múi giờ sang `Europe/London` làm video phát vượt 9 phút không còn lỗi; `America/New_York` cũng đã được kiểm tra phát qua 110 giây không lỗi. Script mặc định dùng `America/New_York` để phù hợp với VPS có IP Mỹ. Đây là lỗi tương thích phiên phát SABR/UMP của YouTube; không phải mọi lỗi phát video đều có cùng nguyên nhân.

## Cài và chạy nhanh

```bash
curl -fsSL https://raw.githubusercontent.com/leduckhuong/machine-yt-vps-fix/main/fix-youtube-vps.sh \
  -o /tmp/fix-youtube-vps.sh
sudo bash /tmp/fix-youtube-vps.sh
```

Sau đó **tải lại tab YouTube** và xem thử ít nhất 60–90 giây. Nếu vẫn lỗi, đóng hoàn toàn rồi mở lại Chrome/Chromium.

Script mặc định:

- Đặt múi giờ `America/New_York` bằng `timedatectl`.
- Lưu múi giờ cũ tại `/var/lib/machine-yt-vps-fix/state.conf`.
- Khởi động lại `yt-controller-agent.service` nếu dịch vụ này tồn tại.
- Không cài thêm package và không kill Chrome thông thường.

## Chạy từ source

```bash
git clone https://github.com/leduckhuong/machine-yt-vps-fix.git
cd machine-yt-vps-fix
chmod +x fix-youtube-vps.sh
sudo ./fix-youtube-vps.sh
```

## Tùy chọn

Chọn múi giờ IANA khác:

```bash
sudo ./fix-youtube-vps.sh --timezone America/Los_Angeles
```

Các múi giờ Mỹ thường dùng:

| Vị trí IP | Timezone |
|---|---|
| Miền Đông: New York, Florida, Virginia | `America/New_York` |
| Miền Trung: Texas, Chicago | `America/Chicago` |
| Miền Núi: Colorado, Denver | `America/Denver` |
| Bờ Tây: California, Oregon, Washington | `America/Los_Angeles` |

Xem trạng thái, không thay đổi hệ thống:

```bash
./fix-youtube-vps.sh --show
```

Không khởi động lại agent:

```bash
sudo ./fix-youtube-vps.sh --no-agent-restart
```

Khôi phục múi giờ trước lần fix đầu tiên:

```bash
sudo ./fix-youtube-vps.sh --restore
```

## Chạy cho nhiều VPS

Ví dụ `hosts.txt`:

```text
root@10.0.0.11
root@10.0.0.12
root@10.0.0.13
```

Chạy tuần tự bằng SSH key:

```bash
while read -r host; do
  ssh "$host" '
    curl -fsSL https://raw.githubusercontent.com/leduckhuong/machine-yt-vps-fix/main/fix-youtube-vps.sh -o /tmp/fix-youtube-vps.sh &&
    bash /tmp/fix-youtube-vps.sh
  '
done < hosts.txt
```

Nếu user SSH không phải root, thay `bash /tmp/fix-youtube-vps.sh` bằng `sudo -n bash /tmp/fix-youtube-vps.sh`.

## Kiểm tra sau khi fix

```bash
timedatectl
date
```

Phát một video dài hơn 1 phút. Nếu vẫn lỗi, nhấp chuột phải vào player → **Copy debug info** / **Sao chép thông tin gỡ lỗi** và kiểm tra `debug_error`.

Script này **không xử lý**:

- “Sign in to confirm you’re not a bot”.
- CAPTCHA hoặc yêu cầu đăng nhập.
- Video bị chặn theo quốc gia/tài khoản.
- Lỗi DNS, mất mạng hoặc mã lỗi player khác.

## Lưu ý về múi giờ

`America/New_York` là UTC−5 vào mùa đông và UTC−4 vào mùa hè. Việc đổi múi giờ không làm thay đổi Unix timestamp hay giờ UTC thực của máy, nhưng có thể thay đổi giờ hiển thị trong log. Nếu biết vị trí IP, nên chọn múi giờ gần vùng đó. Dùng `--restore` nếu cần quay lại.

## License

MIT
