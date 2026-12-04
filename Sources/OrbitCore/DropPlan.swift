import Foundation

/// What happens when files are dropped on a bubble.
public enum DropPlan: Equatable, Sendable {
  case convertEach(Target, [DropInput])
  case singlePDF(DropInput)
  case merge([DropInput])
  case recognizeText([DropInput])
  case copyImages([DropInput])
  case airdrop([URL])
  case trash([URL])
  case nothing
}

/// What a drop on `bubble` does. Conversions, 识别文字 and 复制为图片 use only the files Orbit can read;
/// AirDrop and 废纸篓 take everything dragged. Nothing inside a Photos library is ever trashed.
public func dropPlan(bubble: Bubble, urls: [URL]) -> DropPlan {
  let inputs = supportedInputs(urls)
  switch bubble {
  case .convert(let target):
    return dropPlan(target: target, inputs: inputs)
  case .recognizeText:
    let todo = inputs.filter { $0.format.isImage || $0.format == .pdf }
    return todo.isEmpty ? .nothing : .recognizeText(todo)
  case .copyImage:
    let todo = inputs.filter(\.format.isImage)
    return todo.isEmpty ? .nothing : .copyImages(todo)
  case .zip, .copyPath:
    return .nothing
  case .airdrop:
    return urls.isEmpty ? .nothing : .airdrop(urls)
  case .trash:
    return urls.isEmpty || urls.contains(where: isInsidePhotosLibrary) ? .nothing : .trash(urls)
  }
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
