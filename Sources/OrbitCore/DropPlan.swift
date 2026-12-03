import Foundation

/// What happens when files are dropped on a bubble.
public enum DropPlan: Equatable, Sendable {
  case convertEach(Target, [DropInput])
  case singlePDF(DropInput)
  case merge([DropInput])
  case nothing
}

public func dropPlan(target: Target, inputs: [DropInput]) -> DropPlan {
  if target == .pdf {
    if inputs.count >= 2 { return .merge(inputs) }
    if let only = inputs.first, only.format != .pdf { return .singlePDF(only) }
    return .nothing
  }
  let todo = inputs.filter { $0.format.isImage && $0.format != target.format }
  return todo.isEmpty ? .nothing : .convertEach(target, todo)
}
