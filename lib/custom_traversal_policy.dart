import 'dart:math';

import 'package:flutter/material.dart';

/// Debug label of the focus node that wraps the top bar (settings button), see [RowByRowTraversalPolicy].
const String topBarFocusLabel = "FLauncher top bar";

// The state lives outside of the policy because the policy is recreated whenever the launcher rebuilds.
final Expando<FocusNode> _lastFocusedInRow = Expando<FocusNode>();
FocusNode? _lastFocusedBeforeTopBar;

/// The horizontally scrolling row (category) the [node] belongs to, if any.
ScrollableState? _rowOf(FocusNode node) {
  final context = node.context;
  if (context == null) {
    return null;
  }
  final scrollable = Scrollable.maybeOf(context);
  if (scrollable == null) {
    return null;
  }
  final axis = scrollable.axisDirection;
  return axis == AxisDirection.left || axis == AxisDirection.right ? scrollable : null;
}

bool _isInTopBar(FocusNode node) => node.ancestors.any((ancestor) => ancestor.debugLabel == topBarFocusLabel);

/// This traversal policy manage the up and down direction to be totally
/// predictable.
/// Going up or down will always go to the next or previous row. All other
/// traversal policy try to be smart, and in some cases can skip rows when
/// going up or down.
class RowByRowTraversalPolicy extends FocusTraversalPolicy with DirectionalFocusTraversalPolicyMixin {
  @override
  Iterable<FocusNode> sortDescendants(Iterable<FocusNode> descendants, FocusNode currentNode) => descendants;

  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    List<FocusNode>? nodes = currentNode.nearestScope?.traversalDescendants.toList();
    if (nodes == null) {
      return super.inDirection(currentNode, direction);
    }

    NodeSearcher searcher = NodeSearcher(direction);
    final fromTopBar = _isInTopBar(currentNode);
    if (!fromTopBar) {
      final row = _rowOf(currentNode);
      if (row != null) {
        _lastFocusedInRow[row] = currentNode;
      }
    }
    // Coming back from the top bar returns to where the focus was, instead of scrolling to the row below it.
    if (direction == TraversalDirection.down && fromTopBar) {
      final previous = _lastFocusedBeforeTopBar;
      if (previous != null && previous.context != null && nodes.contains(previous)) {
        previous.requestFocus();
        return true;
      }
    }
    // The top bar is pinned to the screen while the rows scroll: once the row above is scrolled off the screen the top
    // bar would look like the nearest thing above it. Going up from the content must reach the row above (which then
    // scrolls into view), the top bar is only reached from the first row.
    if (direction == TraversalDirection.up && !_isInTopBar(currentNode)) {
      final rowCandidates = searcher.findCandidates(nodes.where((node) => !_isInTopBar(node)).toList(), currentNode);
      if (rowCandidates.isNotEmpty) {
        _focusRemembered(nodes, searcher.findBestFocusNode(rowCandidates, currentNode), direction);
        return true;
      }
    }
    List<CandidateNode> candidates = searcher.findCandidates(nodes, currentNode);
    if (candidates.isEmpty) {
      return super.inDirection(currentNode, direction);
    }
    FocusNode nextNode = searcher.findBestFocusNode(candidates, currentNode);
    if (!fromTopBar && _isInTopBar(nextNode)) {
      _lastFocusedBeforeTopBar = currentNode;
    }
    _focusRemembered(nodes, nextNode, direction);
    return true;
  }

  /// Focuses [best], or the card that was last focused in the same row when moving between rows, so that every row
  /// keeps its position.
  void _focusRemembered(List<FocusNode> nodes, FocusNode best, TraversalDirection direction) {
    if (direction == TraversalDirection.up || direction == TraversalDirection.down) {
      final row = _rowOf(best);
      final remembered = row == null ? null : _lastFocusedInRow[row];
      if (remembered != null && remembered.context != null && nodes.contains(remembered)) {
        remembered.requestFocus();
        return;
      }
    }
    best.requestFocus();
  }
}

class NodeSearcher {
  final TraversalDirection directionToSearch;

  NodeSearcher(this.directionToSearch);

  /// should be called first
  List<CandidateNode> findCandidates(List<FocusNode> nodes, FocusNode from) {
    List<FocusNode> copy = List.from(nodes, growable: true);

    switch (directionToSearch) {
      case TraversalDirection.up:
        copy.removeWhere((element) => element.isBelowOrEquals(from));
        break;
      case TraversalDirection.down:
        copy.removeWhere((element) => element.isAboveOrEquals(from));
        break;
      case TraversalDirection.right:
        copy.removeWhere((element) => element.isLeftToOrEquals(from) || !element.isOnTheSameRow(from));
        break;
      case TraversalDirection.left:
        copy.removeWhere((element) => element.isRightToOrEquals(from) || !element.isOnTheSameRow(from));
        break;
    }
    return toCandidateNodes(copy);
  }

  FocusNode findBestFocusNode(List<CandidateNode> nodes, FocusNode from) {
    List<FocusNode> candidates = toFocusNodes(nodes);

    return candidates.reduce((bestNode, challenger) {
      if (directionToSearch == TraversalDirection.down && challenger.isAbove(bestNode)) {
        return challenger;
      } else if (directionToSearch == TraversalDirection.up && challenger.isBelow(bestNode)) {
        return challenger;
      } else if (directionToSearch == TraversalDirection.left && challenger.isRightTo(bestNode)) {
        return challenger;
      } else if (directionToSearch == TraversalDirection.right && challenger.isLeftTo(bestNode)) {
        return challenger;
      }
      // compute the element which is the closest horizontally
      if (challenger.isOnTheSameRow(bestNode) && challenger.distance(from) < bestNode.distance(from)) {
        return challenger;
      }
      return bestNode;
    });
  }
}

/// An internal object to use the [NodeSearcher] class as expected
class CandidateNode {
  final FocusNode node;

  CandidateNode(this.node);
}

/// Some conversion utilities used internally
List<CandidateNode> toCandidateNodes(List<FocusNode> nodes) => nodes.map((e) => CandidateNode(e)).toList();

List<FocusNode> toFocusNodes(List<CandidateNode> nodes) => nodes.map((e) => e.node).toList();

/// A few extension methods to the [FocusNode] to be able to compare their
/// respective position easily.
extension Geometry on FocusNode {
  bool isBelow(FocusNode other) {
    return rect.center.dy.round() > other.rect.center.dy.round();
  }

  bool isBelowOrEquals(FocusNode other) {
    return rect.center.dy.round() >= other.rect.center.dy.round();
  }

  bool isRightTo(FocusNode other) {
    return rect.center.dx.round() > other.rect.center.dx.round();
  }

  bool isRightToOrEquals(FocusNode other) {
    return rect.center.dx.round() >= other.rect.center.dx.round();
  }

  bool isLeftTo(FocusNode other) {
    return rect.center.dx.round() < other.rect.center.dx.round();
  }

  bool isLeftToOrEquals(FocusNode other) {
    return rect.center.dx.round() <= other.rect.center.dx.round();
  }

  bool isAbove(FocusNode other) {
    return rect.center.dy.round() < other.rect.center.dy.round();
  }

  bool isAboveOrEquals(FocusNode other) {
    return rect.center.dy.round() <= other.rect.center.dy.round();
  }

  bool isOnTheSameRow(FocusNode other) {
    return rect.center.dy.round() == other.rect.center.dy.round();
  }

  double distance(FocusNode other) {
    return sqrt(pow(rect.center.dx.round() - other.rect.center.dx.round(), 2) +
        pow(rect.center.dy.round() - other.rect.center.dy.round(), 2));
  }
}
