import 'package:flutter_test/flutter_test.dart';
import 'package:jebena/core/team_split.dart';

void main() {
  test('alternates players between two teams by default', () {
    final split = TeamSplit.alternate(['A', 'B', 'C', 'D', 'E']);
    expect(split.teamOne, ['A', 'C', 'E']);
    expect(split.teamTwo, ['B', 'D']);
    expect(split.teamOneSeats, [0, 2, 4]);
    expect(split.teamTwoSeats, [1, 3]);
  });

  test('accepts editable team assignments', () {
    final split = TeamSplit.fromAssignments(
      ['A', 'B', 'C', 'D'],
      [false, true, true, false],
    );
    expect(split.teamOne, ['B', 'C']);
    expect(split.teamTwo, ['A', 'D']);
    expect(split.teamOneSeats, [1, 2]);
    expect(split.teamTwoSeats, [0, 3]);
  });

  test('requires at least one player on each team', () {
    expect(
      () => TeamSplit.fromAssignments(['A', 'B'], [true, true]),
      throwsArgumentError,
    );
  });
}
