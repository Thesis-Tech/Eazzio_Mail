import '../models/thread_model.dart';

class ParsedSearchFilters {
  final String? from;
  final String? to;
  final String? subject;
  final bool? hasAttachment;
  final bool? isUnread;
  final bool? isStarred;
  final DateTime? afterDate;
  final DateTime? beforeDate;
  final List<String> freeTextTerms;

  const ParsedSearchFilters({
    this.from,
    this.to,
    this.subject,
    this.hasAttachment,
    this.isUnread,
    this.isStarred,
    this.afterDate,
    this.beforeDate,
    this.freeTextTerms = const [],
  });

  bool get isEmpty =>
      from == null &&
      to == null &&
      subject == null &&
      hasAttachment == null &&
      isUnread == null &&
      isStarred == null &&
      afterDate == null &&
      beforeDate == null &&
      freeTextTerms.isEmpty;

  bool matches(ThreadModel thread) {
    if (from != null && !thread.sender.toLowerCase().contains(from!.toLowerCase())) {
      return false;
    }

    if (subject != null && !thread.subject.toLowerCase().contains(subject!.toLowerCase())) {
      return false;
    }

    if (hasAttachment != null) {
      final hasAtt = thread.hasAttachments ||
          thread.snippet.toLowerCase().contains('attached') ||
          thread.snippet.toLowerCase().contains('.pdf') ||
          thread.snippet.toLowerCase().contains('.png');
      if (hasAttachment! != hasAtt) {
        return false;
      }
    }

    if (isUnread != null) {
      final unread = !thread.isRead;
      if (isUnread! != unread) {
        return false;
      }
    }

    if (isStarred != null) {
      if (isStarred! != thread.isStarred) {
        return false;
      }
    }

    if (afterDate != null && thread.lastMessageAt.isBefore(afterDate!)) {
      return false;
    }

    if (beforeDate != null && thread.lastMessageAt.isAfter(beforeDate!)) {
      return false;
    }

    if (freeTextTerms.isNotEmpty) {
      final searchableContent = '${thread.subject} ${thread.sender} ${thread.snippet}'.toLowerCase();
      for (final term in freeTextTerms) {
        if (!searchableContent.contains(term.toLowerCase())) {
          return false;
        }
      }
    }

    return true;
  }
}

class SearchQueryParser {
  /// Parses standard email search query operators (has:attachment, from:, is:unread, after:).
  static ParsedSearchFilters parse(String rawQuery) {
    if (rawQuery.trim().isEmpty) {
      return const ParsedSearchFilters();
    }

    String? from;
    String? to;
    String? subject;
    bool? hasAttachment;
    bool? isUnread;
    bool? isStarred;
    DateTime? afterDate;
    DateTime? beforeDate;
    final freeTextTerms = <String>[];

    // Regex matching operators like `key:value`, `key:"quoted value"`, `"quoted term"`, or `word`
    final regex = RegExp(r'(?:(\w+):(?:"([^"]+)"|(\S+)))|(?:"([^"]+)")|(\S+)');
    final matches = regex.allMatches(rawQuery);

    for (final match in matches) {
      final operator = match.group(1)?.toLowerCase();
      final opValue = match.group(2) ?? match.group(3);
      final quotedTerm = match.group(4);
      final singleTerm = match.group(5);

      if (operator != null && opValue != null) {
        final val = opValue.trim();
        switch (operator) {
          case 'from':
            from = val;
            break;
          case 'to':
            to = val;
            break;
          case 'subject':
            subject = val;
            break;
          case 'has':
            if (val.toLowerCase() == 'attachment') {
              hasAttachment = true;
            }
            break;
          case 'is':
            final isVal = val.toLowerCase();
            if (isVal == 'unread') {
              isUnread = true;
            } else if (isVal == 'read') {
              isUnread = false;
            } else if (isVal == 'starred') {
              isStarred = true;
            } else if (isVal == 'unstarred') {
              isStarred = false;
            }
            break;
          case 'after':
          case 'since':
            afterDate = DateTime.tryParse(val);
            break;
          case 'before':
          case 'until':
            beforeDate = DateTime.tryParse(val);
            break;
          default:
            freeTextTerms.add('$operator:$val');
            break;
        }
      } else if (quotedTerm != null && quotedTerm.trim().isNotEmpty) {
        freeTextTerms.add(quotedTerm.trim());
      } else if (singleTerm != null && singleTerm.trim().isNotEmpty) {
        freeTextTerms.add(singleTerm.trim());
      }
    }

    return ParsedSearchFilters(
      from: from,
      to: to,
      subject: subject,
      hasAttachment: hasAttachment,
      isUnread: isUnread,
      isStarred: isStarred,
      afterDate: afterDate,
      beforeDate: beforeDate,
      freeTextTerms: freeTextTerms,
    );
  }

  /// Suggests operator completions based on the active word.
  static List<String> getOperatorSuggestions(String input) {
    const allOperators = [
      'has:attachment',
      'from:',
      'is:unread',
      'after:',
      'is:starred',
      'subject:',
      'to:',
    ];

    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      return allOperators;
    }

    // Get the active word at the end
    final parts = input.split(' ');
    final lastWord = parts.isNotEmpty ? parts.last.toLowerCase() : '';

    if (lastWord.isEmpty) {
      return allOperators;
    }

    final filtered = allOperators.where((op) => op.toLowerCase().startsWith(lastWord)).toList();
    if (filtered.isNotEmpty) {
      return filtered;
    }

    // Secondary partial matching
    return allOperators.where((op) => op.toLowerCase().contains(lastWord)).toList();
  }
}
