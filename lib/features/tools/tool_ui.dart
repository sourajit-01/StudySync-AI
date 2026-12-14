import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'study_ai_client.dart';

String textOf(Map<String, dynamic> row, String field, [String fallback = '']) =>
    row[field]?.toString() ?? fallback;

List<Map<String, dynamic>> mapsOf(Object? value) => value is List
    ? value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : [];

String rowId() => DateTime.now().microsecondsSinceEpoch.toString();

List<Map<String, dynamic>> recentRows(List<Map<String, dynamic>> input) =>
    [...input]..sort((a, b) => textOf(b, 'date').compareTo(textOf(a, 'date')));

void notify(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

String readableError(Object error) {
  final text = error
      .toString()
      .replaceFirst(RegExp(r'^Exception: '), '')
      .trim();
  return text.isEmpty || text.length > 230
      ? 'Something went wrong. Please try again.'
      : text;
}

class ToolHero extends StatelessWidget {
  const ToolHero({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.icon,
  });
  final String eyebrow, title, description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final assistant = eyebrow.toLowerCase().contains('copilot');
    final accent = assistant ? c.primaryContainer : c.tertiaryContainer;
    final ink = assistant ? c.onPrimaryContainer : c.onTertiaryContainer;
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 7, 0, 15),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.outlineVariant)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ChapterTag(assistant ? '03  /  $eyebrow' : eyebrow),
                const SizedBox(height: 6),
                Text(
                  title,
                  style: theme.textTheme.headlineMedium?.copyWith(height: 1.06),
                ),
                const SizedBox(height: 6),
                Text(
                  description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: c.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 13),
          Transform.rotate(
            angle: .09,
            child: Container(
              height: 66,
              width: 57,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: ink.withValues(alpha: .24)),
              ),
              child: Icon(icon, color: ink, size: 28),
            ),
          ),
        ],
      ),
    );
  }
}

class ToolTile extends StatelessWidget {
  const ToolTile({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.trailing,
  });
  final IconData icon;
  final String title, description;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.outlineVariant),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        leading: Container(
          width: 37,
          height: 42,
          decoration: BoxDecoration(
            color: c.tertiaryContainer,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(icon, size: 20, color: c.onTertiaryContainer),
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          description,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: trailing ?? const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

class AiUnavailable extends StatelessWidget {
  const AiUnavailable({super.key, this.description});
  final String? description;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: c.secondaryContainer,
      child: ListTile(
        leading: Icon(Icons.cloud_off_outlined, color: c.onSecondaryContainer),
        title: Text(
          'AI isn’t connected',
          style: TextStyle(
            color: c.onSecondaryContainer,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(
          description ?? StudyAiClient.unavailableReason(),
          style: TextStyle(color: c.onSecondaryContainer),
        ),
      ),
    );
  }
}

class GeneratedText extends StatelessWidget {
  const GeneratedText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sections = text.replaceAll('\r\n', '\n').split('```');
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < sections.length; i++)
            if (sections[i].trim().isNotEmpty)
              if (i.isOdd)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Text(
                      sections[i].trim(),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                )
              else
                for (final line in sections[i].trim().split('\n'))
                  if (line.isEmpty)
                    const SizedBox(height: 7)
                  else
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text.rich(
                        TextSpan(
                          style: line.startsWith('#')
                              ? theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                )
                              : theme.textTheme.bodyMedium?.copyWith(
                                  height: 1.43,
                                ),
                          children: [
                            for (final (index, value)
                                in line
                                    .replaceFirst(RegExp(r'^#{1,6}\s+'), '')
                                    .replaceFirst(RegExp(r'^[-*]\s+'), '• ')
                                    .split('**')
                                    .indexed)
                              TextSpan(
                                text: value,
                                style: index.isOdd
                                    ? const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      )
                                    : null,
                              ),
                          ],
                        ),
                      ),
                    ),
        ],
      ),
    );
  }
}
