// Saved history returned by mapvot-api. No estimates or generated past activity.
import 'links.dart';

class CycleStat {
  CycleStat.fromJson(Map<String, dynamic> json)
    : startsAt = DateTime.parse(json['startsAt'] as String),
      clusterId = json['clusterId'] as String,
      votes = savedMarks(json['marks'] as Map<String, dynamic>),
      emo = savedFeelings(json['feelings'] as Map<String, dynamic>),
      against = ((json['claims'] as Map)['against'] as num).toInt(),
      support = ((json['claims'] as Map)['support'] as num).toInt(),
      byCountry = json['byCountry'] as Map<String, dynamic>;

  final DateTime startsAt;
  final String clusterId;
  final Map<Mark, int> votes;
  final Map<String, int> emo;
  final int against, support;
  final Map<String, dynamic> byCountry;
  int get claimTotal => against + support;
  int get voteTotal => votes.values.fold(0, (a, b) => a + b);
  int get emoTotal => emo.values.fold(0, (a, b) => a + b);
}

class MonthRow {
  MonthRow.fromJson(Map<String, dynamic> json)
    : id = json['clusterId'] as String,
      title = json['title'] as String,
      firstAt = DateTime.parse(json['firstAt'] as String),
      lastAt = DateTime.parse(json['lastAt'] as String),
      days = (json['days'] as num).toInt(),
      live = json['live'] as bool,
      joined = (json['joined'] as num).toInt(),
      votes = savedMarks(json['marks'] as Map<String, dynamic>);

  final String id, title;
  final DateTime firstAt, lastAt;
  final int days, joined;
  final bool live;
  final Map<Mark, int> votes;
}
