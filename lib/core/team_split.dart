class TeamSplit {
  const TeamSplit({
    required this.teamOne,
    required this.teamTwo,
    this.teamOneSeats = const [],
    this.teamTwoSeats = const [],
  });

  final List<String> teamOne;
  final List<String> teamTwo;
  final List<int> teamOneSeats;
  final List<int> teamTwoSeats;

  factory TeamSplit.alternate(List<String> players) =>
      TeamSplit.fromAssignments(
        players,
        [for (var index = 0; index < players.length; index++) index.isEven],
      );

  factory TeamSplit.fromAssignments(
    List<String> players,
    List<bool> teamOneAssignments,
  ) {
    if (players.length != teamOneAssignments.length) {
      throw ArgumentError('Each player needs a team assignment.');
    }
    final teamOne = <String>[];
    final teamTwo = <String>[];
    final teamOneSeats = <int>[];
    final teamTwoSeats = <int>[];
    for (var index = 0; index < players.length; index++) {
      if (teamOneAssignments[index]) {
        teamOne.add(players[index]);
        teamOneSeats.add(index);
      } else {
        teamTwo.add(players[index]);
        teamTwoSeats.add(index);
      }
    }
    if (teamOne.isEmpty || teamTwo.isEmpty) {
      throw ArgumentError('Both teams need at least one player.');
    }
    return TeamSplit(
      teamOne: teamOne,
      teamTwo: teamTwo,
      teamOneSeats: teamOneSeats,
      teamTwoSeats: teamTwoSeats,
    );
  }
}
