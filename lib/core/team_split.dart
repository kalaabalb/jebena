class TeamSplit {
  const TeamSplit({required this.teamOne, required this.teamTwo});

  final List<String> teamOne;
  final List<String> teamTwo;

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
    for (var index = 0; index < players.length; index++) {
      (teamOneAssignments[index] ? teamOne : teamTwo).add(players[index]);
    }
    if (teamOne.isEmpty || teamTwo.isEmpty) {
      throw ArgumentError('Both teams need at least one player.');
    }
    return TeamSplit(teamOne: teamOne, teamTwo: teamTwo);
  }
}
