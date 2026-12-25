/// What a deadline or a piece of news is about, for the student to sort by.
library;

import 'package:deadline_engine/deadline_engine.dart';

enum Category {
  study('Class work'),
  payment('Fees and bills'),
  form('Forms'),
  interview('Interviews'),
  event('Events'),
  appointment('Appointments'),
  travel('Travel'),
  dayOff('Days off'),
  other('Other');

  final String label;

  const Category(this.label);
}

Category? _of(String text) => switch (generalKindOf(text)) {
  GeneralKind.study => Category.study,
  GeneralKind.payment => Category.payment,
  GeneralKind.form => Category.form,
  GeneralKind.interview => Category.interview,
  GeneralKind.event => Category.event,
  GeneralKind.appointment => Category.appointment,
  GeneralKind.travel => Category.travel,
  GeneralKind.dayOff => Category.dayOff,
  GeneralKind.news => Category.other,
  null => null,
};

/// The category of a deadline. [said] is the message or mail it comes from.
Category categoryOf(Deadline d, [String said = '']) {
  if (d.id.startsWith('general:')) {
    return _of(d.title) ?? _of(said) ?? Category.other;
  }
  return switch (d.topic.kind) {
    TaskKind.fee => Category.payment,
    TaskKind.form => Category.form,
    null || TaskKind.other when d.topic.subject == null =>
      _of(d.title) ?? Category.study,
    _ => Category.study,
  };
}

Category categoryOfFinding(Finding f, [String said = '']) =>
    _of(f.title) ?? _of(said) ?? Category.other;
