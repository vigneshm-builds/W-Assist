/// "This is wrong": what the student can put right, and what the app learns.
library;

import 'package:deadline_engine/deadline_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../core/radar.dart';
import '../core/wording.dart';
import '../ui/panel.dart';
import '../ui/scope.dart';
import 'due_screen.dart';

/// Leads to what can be wrong with a deadline or with news.
class WrongTile extends StatelessWidget {
  final Deadline? deadline;
  final Finding? finding;

  /// The mail it was read from, if it was one.
  final ChatMessage? mail;

  /// Takes a deadline off the list, for what is none.
  final VoidCallback? onNone;

  const WrongTile({
    this.deadline,
    this.finding,
    this.mail,
    this.onNone,
    super.key,
  });

  Future<void> _ask(BuildContext context) async {
    final mail = this.mail;
    final open = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        Widget choice(IconData icon, String title, String text, Object open) =>
            ListTile(
              leading: Icon(icon),
              title: Text(title),
              subtitle: Text(text),
              onTap: () => Navigator.of(context).pop(open),
            );
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    'What is wrong?',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (deadline case final d?)
                  choice(
                    Icons.event_outlined,
                    'The date',
                    'Set the right one',
                    DueScreen(deadline: d),
                  ),
                choice(
                  Icons.edit_outlined,
                  'The name',
                  deadline != null && mail == null
                      ? 'Write another one, or choose the subject'
                      : 'Write another one',
                  NameScreen(deadline: deadline, finding: finding),
                ),
                if (mail != null && sentencesOf(mail.text).isNotEmpty)
                  choice(
                    Icons.short_text,
                    'The summary',
                    'Choose the sentences that matter',
                    SummaryScreen(mail),
                  ),
                if (onNone != null)
                  choice(
                    Icons.close,
                    'It is not a deadline',
                    'Take it off your list',
                    onNone!,
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
    if (open is VoidCallback) open();
    if (open is Widget && context.mounted) {
      await Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => open));
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.flag_outlined),
    title: const Text('This is wrong'),
    subtitle: const Text('Put it right, and the app learns from it'),
    onTap: () => _ask(context),
  );
}

/// Gives a deadline or news another name.
class NameScreen extends StatefulWidget {
  final Deadline? deadline;
  final Finding? finding;

  const NameScreen({this.deadline, this.finding, super.key});

  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  late final _name = TextEditingController(
    text: titleInWords(widget.deadline?.title ?? widget.finding!.title),
  );

  /// What stands for the subject in the name now.
  late String? _inName =
      widget.deadline?.topic.subject ?? widget.deadline?.topic.unknownSubject;
  Subject? _subject;
  bool _isSaving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _choose(Subject subject) {
    final old = _inName;
    final text = _name.text;
    final at = old == null ? -1 : text.toLowerCase().indexOf(old.toLowerCase());
    setState(() {
      _subject = subject;
      _inName = subject.name;
      _name.text = at < 0
          ? '${subject.name} $text'
          : text.replaceRange(at, at + old!.length, subject.name);
    });
  }

  Future<void> _save(Radar radar) async {
    final name = _name.text.trim();
    if (name.isEmpty || _isSaving) return;
    setState(() => _isSaving = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    Future<void> Function()? undo;
    if (widget.deadline case final d?) {
      undo = await radar.correctName(d, name, subject: _subject);
    } else if (widget.finding case final f?) {
      await radar.rename(f.groupId, f.id, name);
      undo = () => radar.takeBack(f.groupId);
    }
    navigator.pop();
    showDone(messenger, 'Name changed', onUndo: undo);
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final text = Theme.of(context).textTheme;
    final d = widget.deadline;
    final word = d?.topic.subject == null ? d?.topic.unknownSubject : null;
    final subjects = d == null || isMailGroup(d.groupId)
        ? const <Subject>[]
        : radar.subjects;
    return Scaffold(
      appBar: AppBar(title: const Text('Change the name')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            maxLines: null,
            keyboardType: TextInputType.text,
            decoration: InputDecoration(
              labelText: 'What is it?',
              errorText: _name.text.trim().isEmpty ? 'Write a name' : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (subjects.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('Which subject is it?', style: text.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final s in subjects)
                  ChoiceChip(
                    label: Text(s.name),
                    selected: _inName == s.name,
                    onSelected: (_) => _choose(s),
                  ),
              ],
            ),
            if (word != null && _subject != null) ...[
              const SizedBox(height: 8),
              Text(
                'From now on “$word” means ${_subject!.name}.',
                style: text.bodyMedium,
              ),
            ],
          ],
          const SizedBox(height: 32),
          FilledButton(
            onPressed: _isSaving ? null : () => _save(radar),
            child: const Text('Save name'),
          ),
        ],
      ),
    );
  }
}

/// Lets the student say which sentences of a mail tell what matters.
class SummaryScreen extends StatefulWidget {
  final ChatMessage mail;

  const SummaryScreen(this.mail, {super.key});

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  static const _most = 2;

  Set<String>? _picked;

  Future<void> _save(Radar radar, Set<String> picked) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await radar.pickSummary(widget.mail, picked);
    navigator.pop();
    showDone(
      messenger,
      'Summary changed',
      onUndo: () => radar.takeBack(widget.mail.groupId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final radar = RadarScope.of(context);
    final sentences = <String, String>{
      for (final s in sentencesOf(widget.mail.text)) sentenceKey(s): s,
    };
    final picked = _picked ??= {
      for (final key in radar.summaryOf(widget.mail).keys)
        if (sentences.containsKey(key)) key,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('What matters here?')),
      body: ListView(
        padding: EdgeInsets.only(
          top: 8,
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          PanelNote(
            'Choose one or two sentences. In the next mails from '
            '${widget.mail.sender}, the app looks for sentences like them.',
          ),
          Panel(
            children: [
              for (final MapEntry(:key, value: said) in sentences.entries)
                CheckboxListTile(
                  key: ValueKey(key),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(said),
                  value: picked.contains(key),
                  onChanged: !picked.contains(key) && picked.length == _most
                      ? null
                      : (on) => setState(
                          () => on! ? picked.add(key) : picked.remove(key),
                        ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
            child: FilledButton(
              onPressed: picked.isEmpty ? null : () => _save(radar, picked),
              child: const Text('Save summary'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks which word of a message named the day that the app did not read.
Future<({String word, String meaning})?> askForWord(
  BuildContext context, {
  required List<String> words,
  required List<String> meanings,
}) => showDialog<({String word, String meaning})>(
  context: context,
  builder: (_) => _WordDialog(words, meanings),
);

class _WordDialog extends StatefulWidget {
  final List<String> words;
  final List<String> meanings;

  const _WordDialog(this.words, this.meanings);

  @override
  State<_WordDialog> createState() => _WordDialogState();
}

class _WordDialogState extends State<_WordDialog> {
  String? _word;
  late String _meaning = widget.meanings.first;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Did a word say the day?'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'The message has words the app does not know. Which one means '
            '${widget.meanings.map(dayNameInWords).join(' or ')}?',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final w in widget.words)
                ChoiceChip(
                  label: Text(w),
                  selected: w == _word,
                  onSelected: (_) => setState(() => _word = w),
                ),
            ],
          ),
          if (_word != null && widget.meanings.length > 1) ...[
            const SizedBox(height: 16),
            Text('“$_word” means'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final m in widget.meanings)
                  ChoiceChip(
                    label: Text(dayNameInWords(m)),
                    selected: m == _meaning,
                    onSelected: (_) => setState(() => _meaning = m),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('None of them'),
      ),
      TextButton(
        onPressed: _word == null
            ? null
            : () =>
                  Navigator.of(context).pop((word: _word!, meaning: _meaning)),
        child: const Text('Remember it'),
      ),
    ],
  );
}
