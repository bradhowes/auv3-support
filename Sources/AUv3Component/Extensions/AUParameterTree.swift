// Copyright © 2025, 2026 Brad Howes. All rights reserved.

import AudioToolbox.AUParameters

public extension AUParameterTree {

  /**
   Access parameter in tree via something that can be provide an AUParameterAddress via `rawValue`.

   - parameter source: entity containing the address to fetch
   - returns: the found value
   */
  @inlinable
  func parameter<A: RawRepresentable>(source: A) -> AUParameter? where A.RawValue == AUParameterAddress {
    parameter(withAddress: source.rawValue)
  }
}

extension AUParameterTree {

  /// Provide pseudo-@dynamicMemberLookup functionality to AUParameterTree
  public var dynamicMemberLookup: AUParameterNodeDML { .group(self) }
}

@dynamicMemberLookup
public enum AUParameterNodeDML {
  case group(AUParameterGroup)
  case param(AUParameter)

  public var group: AUParameterGroup? {
    guard case .group(let group) = self else { return nil }
    return group
  }

  public var parameter: AUParameter? {
    guard case .param(let param) = self else { return nil }
    return param
  }

  public subscript(dynamicMember identifier: String) -> AUParameterNodeDML? {
    guard case .group(let group) = self else { return nil }
    for each in group.children where each.identifier == identifier {
      switch each {
      case let group as AUParameterGroup: return .group(group)
      case let param as AUParameter: return .param(param)
      default: break // can not happen
      }
    }
    return nil
  }
}
