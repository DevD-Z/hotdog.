# hotdog. rejoin

ชุดทดสอบ Sessions สำหรับ Cloud Phone Android arm64 ที่มี Root ใช้ HotdogControl.apk คู่กับ main ในรุ่นเดียวกัน

## ติดตั้ง

สำหรับสภาพแวดล้อม Termux ที่มี curl แล้ว ให้หยุดงานเดิมก่อน จากนั้นเรียกครั้งเดียว

```sh
curl -fsSL --retry 3 https://raw.githubusercontent.com/DevD-Z/hotdog./main/setup.sh | bash -s -- --no-run
```

สคริปต์ตรวจ SHA-256 ของทั้งสองไฟล์จาก version.json และสำรอง main เดิมไว้ที่ ~/hotdog/main.previous หากติดตั้ง APK อัตโนมัติไม่ได้ ให้ตรวจสิทธิ์ Root และลายเซ็นก่อนลองใหม่

## ทดสอบตามลำดับ

1. เปิด hotdog. rejoin → Sessions → อุปกรณ์ แล้วกด ทดสอบ
2. ตรวจว่าจอทดสอบมีภาพเคลื่อนไหวและหมายเลข Display มากกว่า 0 การแสดงผลผ่านหน้าต่างทดสอบได้ยังไม่ยืนยันสิทธิ์เปิด Activity
3. กด Stop เมื่อทดสอบเสร็จ หาก Android ปฏิเสธสิทธิ์ อย่าถือว่ารองรับเกมหลายจอ
4. สำหรับเครื่องที่อนุญาต ให้เลือกแอปที่ได้รับอนุญาตและปิด FloatingApp แล้วหนึ่งแพ็กเกจ เริ่มจากค่า Custom แบบไม่จำกัด CPU/RAM ก่อน ทดสอบทีละจอ
5. ตั้งโหมดเปิดเกมเป็น Virtual Display ในหน้าตั้งค่าเมื่อต้องการให้ Launch และ Rejoin ใช้จอแยก

เปิดหน้า Sessions ค้างไว้เมื่อตรวจจาก Direct CLI

```sh
hotdog --cmd session-capabilities
hotdog --cmd session-list
```

ชุดนี้ยังไม่ผ่านการทดสอบ Roblox บน Cloud Phone ไม่มีการรับรองจำนวนจอหรือการควบคุมทรัพยากรของแต่ละ kernel ใช้การลงชื่อเข้าใช้ผ่านตัวแอปตามปกติ ฟังก์ชันย้ายคุกกี้ ย้ายบัญชีผ่าน vault และงานที่ใช้คีย์บริการส่วนตัวไม่เปิดใช้ในชุดสาธารณะ
