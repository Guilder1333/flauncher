/*
 * FLauncher
 * Copyright (C) 2021  Étienne Fesser
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'package:flauncher/custom_traversal_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FocusNode topBar;
  late List<FocusNode> rows;

  setUp(() {
    topBar = FocusNode(debugLabel: "settings button");
    rows = List.generate(3, (index) => FocusNode(debugLabel: "row $index"));
  });

  tearDown(() {
    topBar.dispose();
    for (final row in rows) {
      row.dispose();
    }
  });

  /// A top bar pinned above a 100px high viewport that shows 100px of three 100px high rows scrolled by [offset].
  Future<void> pump(WidgetTester tester, double offset) => tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: FocusScope(
            child: FocusTraversalGroup(
              policy: RowByRowTraversalPolicy(),
              child: Column(
                children: [
                  Focus(
                    debugLabel: topBarFocusLabel,
                    canRequestFocus: false,
                    child: Focus(focusNode: topBar, child: SizedBox(height: 50, width: 50)),
                  ),
                  SizedBox(
                    height: 100,
                    child: SingleChildScrollView(
                      controller: ScrollController(initialScrollOffset: offset),
                      child: Column(
                        children:
                            rows.map((row) => Focus(focusNode: row, child: SizedBox(height: 100, width: 100))).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  testWidgets("going up reaches the row above even when it is scrolled above the top bar", (tester) async {
    await pump(tester, 100);
    rows[1].requestFocus();
    await tester.pump();

    final moved =
        FocusTraversalGroup.of(tester.element(find.byType(Column).first)).inDirection(rows[1], TraversalDirection.up);

    await tester.pump();
    expect(moved, isTrue);
    expect(rows[0].hasPrimaryFocus, isTrue);
    expect(topBar.hasPrimaryFocus, isFalse);
  });

  testWidgets("going up from the first row reaches the top bar", (tester) async {
    await pump(tester, 0);
    rows[0].requestFocus();
    await tester.pump();

    FocusTraversalGroup.of(tester.element(find.byType(Column).first)).inDirection(rows[0], TraversalDirection.up);
    await tester.pump();

    expect(topBar.hasPrimaryFocus, isTrue);
  });

  testWidgets("going down from the top bar reaches the first visible row", (tester) async {
    await pump(tester, 0);
    topBar.requestFocus();
    await tester.pump();

    FocusTraversalGroup.of(tester.element(find.byType(Column).first)).inDirection(topBar, TraversalDirection.down);
    await tester.pump();

    expect(rows[0].hasPrimaryFocus, isTrue);
  });

  testWidgets("going up and down between rows is unchanged", (tester) async {
    await pump(tester, 0);
    rows[0].requestFocus();
    await tester.pump();
    final policy = FocusTraversalGroup.of(tester.element(find.byType(Column).first));

    policy.inDirection(rows[0], TraversalDirection.down);
    await tester.pump();
    expect(rows[1].hasPrimaryFocus, isTrue);
    policy.inDirection(rows[1], TraversalDirection.down);
    await tester.pump();
    expect(rows[2].hasPrimaryFocus, isTrue);
    policy.inDirection(rows[2], TraversalDirection.up);
    await tester.pump();
    expect(rows[1].hasPrimaryFocus, isTrue);
  });

  testWidgets("every row keeps its position when moving between rows and the top bar", (tester) async {
    final cards = List.generate(2, (row) => List.generate(4, (i) => FocusNode(debugLabel: "card $row-$i")));
    addTearDown(() => cards.expand((c) => c).forEach((n) => n.dispose()));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: FocusScope(
          child: FocusTraversalGroup(
            policy: RowByRowTraversalPolicy(),
            child: Column(
              children: [
                Focus(
                  debugLabel: topBarFocusLabel,
                  canRequestFocus: false,
                  child: Focus(focusNode: topBar, child: SizedBox(height: 50, width: 50)),
                ),
                for (final row in cards)
                  SizedBox(
                    height: 100,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: row.map((n) => Focus(focusNode: n, child: SizedBox(width: 100, height: 100))).toList(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    final policy = FocusTraversalGroup.of(tester.element(find.byType(Column).first));
    Future<void> go(FocusNode from, TraversalDirection d) async {
      policy.inDirection(from, d);
      await tester.pump();
    }

    cards[0][0].requestFocus();
    await tester.pump();
    await go(cards[0][0], TraversalDirection.right);
    await go(cards[0][1], TraversalDirection.right);
    expect(cards[0][2].hasPrimaryFocus, isTrue);
    await go(cards[0][2], TraversalDirection.down);
    final entered = cards[1].firstWhere((n) => n.hasPrimaryFocus); // first visit: whatever the policy picks
    await go(entered, TraversalDirection.left);
    await go(cards[1].firstWhere((n) => n.hasPrimaryFocus), TraversalDirection.left);
    await go(cards[1].firstWhere((n) => n.hasPrimaryFocus), TraversalDirection.left);
    await go(cards[1].firstWhere((n) => n.hasPrimaryFocus), TraversalDirection.left);
    expect(cards[1][0].hasPrimaryFocus, isTrue);
    await go(cards[1][0], TraversalDirection.right);
    expect(cards[1][1].hasPrimaryFocus, isTrue);
    await go(cards[1][1], TraversalDirection.up);
    expect(cards[0][2].hasPrimaryFocus, isTrue); // the first row kept its position
    await go(cards[0][2], TraversalDirection.down);
    expect(cards[1][1].hasPrimaryFocus, isTrue); // and so did the second one

    await go(cards[1][1], TraversalDirection.up);
    await go(cards[0][2], TraversalDirection.up);
    expect(topBar.hasPrimaryFocus, isTrue);
    await go(topBar, TraversalDirection.down);
    expect(cards[0][2].hasPrimaryFocus, isTrue); // back to where it was
  });
}
