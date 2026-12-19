import Charts
import SwiftUI

struct StatusChart: View {
  let summary: StatusSummary
  @Binding var filter: String
  @Environment(\.colorScheme) private var scheme

  private struct Slice: Identifiable {
    let id: String
    let count: Int
    let color: Color
  }

  private var slices: [Slice] {
    let colors: [(String, Color)] = [
      ("not_a_finding", Color(red: 0.04, green: 0.57, blue: 0.25)),
      ("not_applicable", Color(white: scheme == .dark ? 0.55 : 0.23)),
      ("open", Color(red: 0.99, green: 0.36, blue: 0.25)),
      ("not_reviewed", Color(white: 0.83)),
    ]
    var result = colors.map {
      Slice(id: $0.0, count: summary.counts[$0.0, default: 0], color: $0.1)
    }
    if summary.unrecognized > 0 {
      result.append(Slice(id: "unrecognized", count: summary.unrecognized, color: .purple))
    }
    return result
  }

  var body: some View {
    let items = slices
    let nonzero = items.filter { $0.count > 0 }
    VStack(spacing: 10) {
      ZStack {
        if nonzero.isEmpty {
          Circle().strokeBorder(.quaternary, lineWidth: 24)
        } else {
          Chart(nonzero) { item in
            SectorMark(
              angle: .value("Rules", item.count), innerRadius: .ratio(0.64),
              angularInset: nonzero.count == 1 ? 0 : min(1, 80 / Double(summary.total))
            )
            .foregroundStyle(item.color)
            .opacity(filter.isEmpty || filter == item.id ? 1 : 0.45)
          }
          .chartLegend(.hidden)
          .accessibilityHidden(true)
        }
        VStack(spacing: 0) {
          Text(summary.total, format: .number)
            .font(.system(size: 24, weight: .semibold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.55).frame(width: 76)
          Text(summary.total == 1 ? "Rule" : "Rules").font(.caption).foregroundStyle(.secondary)
        }.accessibilityElement(children: .combine)
      }.frame(width: 144, height: 144)

      VStack(spacing: 1) {
        ForEach(items) { item in
          let selected = filter == item.id
          Button {
            filter = selected ? "" : item.id
          } label: {
            HStack(spacing: 7) {
              RoundedRectangle(cornerRadius: 3)
                .fill(item.color)
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(.primary.opacity(0.15)))
                .frame(width: 11, height: 11)
              Text(label(item.id))
              Spacer(minLength: 3)
              Text(item.count, format: .number).monospacedDigit().fontWeight(.semibold)
            }
            .font(.callout)
            .padding(.horizontal, 6).padding(.vertical, 4)
            .background(
              selected ? Color.accentColor.opacity(0.16) : .clear,
              in: RoundedRectangle(cornerRadius: 6)
            )
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .disabled(item.id == "unrecognized")
          .accessibilityAddTraits(selected ? .isSelected : [])
          .help(
            item.id == "unrecognized"
              ? "Unsupported status in source file"
              : selected ? "Clear status filter" : "Filter by " + label(item.id))
        }
      }
      Text("\(summary.reviewed) of \(summary.total) reviewed")
        .font(.caption).foregroundStyle(.secondary)
    }.padding(.vertical, 6)
  }
}
