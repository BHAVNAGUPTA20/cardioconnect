// 90-day postoperative monitoring timeline.
//
// Milestones are generic follow-up prompts (education and check-ins), not
// clinical orders. Clinic-specific dates (INR tests, appointments) come from
// the clinician-entered plan and appointments.

import 'models.dart';

class TimelineMilestone {
  const TimelineMilestone(this.day, this.titleKey, this.bodyKey);
  final int day; // days after discharge (or surgery if discharge unknown)
  final String titleKey;
  final String bodyKey;
}

const List<TimelineMilestone> kMilestones = [
  TimelineMilestone(1, 'tl.d1.title', 'tl.d1.body'),
  TimelineMilestone(7, 'tl.d7.title', 'tl.d7.body'),
  TimelineMilestone(14, 'tl.d14.title', 'tl.d14.body'),
  TimelineMilestone(30, 'tl.d30.title', 'tl.d30.body'),
  TimelineMilestone(45, 'tl.d45.title', 'tl.d45.body'),
  TimelineMilestone(60, 'tl.d60.title', 'tl.d60.body'),
  TimelineMilestone(90, 'tl.d90.title', 'tl.d90.body'),
];

class TimelineState {
  const TimelineState(this.anchor, this.dayNumber);
  final DateTime anchor;
  final int dayNumber; // 0 = discharge day

  bool get within90Days => dayNumber >= 0 && dayNumber <= 90;

  DateTime dateOf(TimelineMilestone m) => anchor.add(Duration(days: m.day));
  bool isPast(TimelineMilestone m) => dayNumber >= m.day;

  TimelineMilestone? get next {
    for (final m in kMilestones) {
      if (m.day > dayNumber) return m;
    }
    return null;
  }
}

TimelineState timelineFor(SurgicalProfile p, DateTime now) {
  final anchor = dateOnly(p.dischargeDate ?? p.surgeryDate);
  return TimelineState(anchor, dateOnly(now).difference(anchor).inDays);
}
