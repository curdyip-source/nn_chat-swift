// Поле количества в окне создания.

import SwiftUI

/// Контрол количества: сохраняет прежний вид (−  N  +), но по тапу в центр даёт
/// ручной ввод с той же механикой, что и у цены — поле очищается при фокусе, чтобы
/// сразу набрать новое значение, не стирая старое. Внешний вид не меняется.
struct CompactQuantityControl: View {
    @Binding var quantity: Int
    let background: Color
    let border: Color
    /// Фокус композера: через него работают «Готово» над клавиатурой и закрытие
    /// клавиатуры тапом мимо — со своим @FocusState поле было композеру не видно.
    let focus: FocusState<ComposerSheetView.FocusField?>.Binding
    let itemID: UUID

    @State var text: String = ""

    var isFocused: Bool {
        focus.wrappedValue == .itemQuantity(itemID)
    }

    var body: some View {
        HStack(spacing: 0) {
            Button {
                quantity = max(1, quantity - 1)
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 28, height: 36)
            }
            .buttonStyle(.plain)

            TextField("", text: $text)
                .focused(focus, equals: .itemQuantity(itemID))
                .environment(\.colorScheme, .light)
                // Та же раскладка, что у цены (см. поле цены), Enter фиксирует количество.
                .keyboardType(.numbersAndPunctuation)
                .submitLabel(.done)
                .multilineTextAlignment(.center)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .frame(minWidth: 34)

            Button {
                quantity = min(999, quantity + 1)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 28, height: 36)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.primary)
        .background(background)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onAppear { text = "\(quantity)" }
        // Кнопки −/+ меняют число — синхронизируем поле, пока оно не редактируется.
        .onChange(of: quantity) { _, newValue in
            if !isFocused { text = "\(newValue)" }
        }
        // Фокус: при входе очищаем (как цена), при выходе — фиксируем валидное значение.
        .onChange(of: isFocused) { _, focused in
            if focused {
                text = ""
            } else {
                commit()
            }
        }
        // Живой ввод: только цифры; пустое поле не трогает количество (зафиксируем на blur).
        .onChange(of: text) { _, newValue in
            let digits = newValue.filter(\.isNumber)
            if digits != newValue {
                text = digits
                return
            }
            if let value = Int(digits) {
                quantity = min(999, max(1, value))
            }
        }
    }

    func commit() {
        let digits = text.filter(\.isNumber)
        if let value = Int(digits) {
            quantity = min(999, max(1, value))
        }
        text = "\(quantity)"
    }
}
