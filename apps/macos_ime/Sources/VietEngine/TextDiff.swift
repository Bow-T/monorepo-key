// TextDiff.swift
// --------------
// Tính phần PHẢI gõ lại khi chữ trên màn hình đổi từ `old` sang `new`, với con trỏ ở
// cuối `old`: giữ nguyên đoạn đầu giống nhau, chỉ xoá + gõ lại đoạn đuôi khác.
//
// Vì sao cần? Mỗi Backspace / ký tự là một sự kiện bàn phím app đích phải xử lý. Xoá cả
// âm tiết rồi gõ lại từ đầu ở MỖI phím ("nghiêng" -> 14 sự kiện cho một phím "g") làm
// app chậm (trình duyệt, Electron) không theo kịp: chữ hiện trễ, nhấp nháy.

public enum TextDiff {

    /// Số ký tự phải xoá từ cuối `old`, và chuỗi phải gõ thêm, để thành `new`.
    /// Đếm theo `Character` vì một Backspace xoá một ký tự người dùng nhìn thấy.
    public static func tailReplacement(from old: String, to new: String) -> (deleteCount: Int, insert: String) {
        var o = old.startIndex
        var n = new.startIndex
        while o < old.endIndex, n < new.endIndex, old[o] == new[n] {
            o = old.index(after: o)
            n = new.index(after: n)
        }
        return (old.distance(from: o, to: old.endIndex), String(new[n...]))
    }
}
