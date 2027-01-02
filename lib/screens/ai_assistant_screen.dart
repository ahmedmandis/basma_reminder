import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/ai_assistant_service.dart';
import '../services/app_controller.dart';
import '../theme/app_theme.dart';

class _ChatMessage {
  final String text;
  final bool isUser;
  final bool actionExecuted;

  const _ChatMessage({
    required this.text,
    required this.isUser,
    this.actionExecuted = false,
  });
}

/// شاشة مساعد بصمتي الذكي (يعمل بالكامل على الجهاز بدون إنترنت أو مفاتيح API).
class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _thinking = false;

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final clean = text.trim();
    if (clean.isEmpty || _thinking) return;
    _inputCtrl.clear();

    setState(() {
      _messages.add(_ChatMessage(text: clean, isUser: true));
      _thinking = true;
    });
    _scrollToBottom();

    final controller = context.read<AppController>();
    final reply = await AiAssistantService.answerQuery(clean, controller);
    if (!mounted) return;
    setState(() {
      _messages.add(
        _ChatMessage(
          text: reply.text,
          isUser: false,
          actionExecuted: reply.actionExecuted,
        ),
      );
      _thinking = false;
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final isEn = AppStrings.of(context).isEn;
    final report = AiAssistantService.generateInsights(
      records: controller.records,
      settings: controller.settings,
    );
    final scoreColor = report.healthScore >= 85
        ? AppColors.success
        : (report.healthScore >= 65 ? AppColors.warning : AppColors.danger);
    final prompts = AiAssistantService.quickPrompts(isEn: isEn);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.auto_awesome_rounded, color: AppColors.primary),
            const SizedBox(width: 8),
            Text(
              isEn ? 'Basmati Smart AI' : 'مساعد بصمتي الذكي',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // كارت درجة الالتزام والتحليل الذكي
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Card(
              color: scoreColor.withValues(alpha: 0.08),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: scoreColor.withValues(alpha: 0.35)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: scoreColor.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${report.healthScore}',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: scoreColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEn
                                    ? 'Attendance Health Score'
                                    : 'درجة الالتزام الشهرية',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                isEn
                                    ? 'On-device AI • Private & offline'
                                    : 'ذكاء اصطناعي على الجهاز • بدون إنترنت وبخصوصية تامة',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (report.monthTrendSummary != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: (report.healthScoreDelta >= 0
                                  ? AppColors.success
                                  : AppColors.warning)
                              .withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          report.monthTrendSummary!,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: report.healthScoreDelta >= 0
                                ? AppColors.success
                                : AppColors.warning,
                          ),
                        ),
                      ),
                    ],
                    if (report.tips.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        '• ${report.tips.first}',
                        style: const TextStyle(fontSize: 12, height: 1.4),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // اختصارات الأسئلة السريعة
          SizedBox(
            height: 42,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: prompts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ActionChip(
                avatar: const Icon(Icons.auto_awesome_rounded, size: 15),
                label: Text(prompts[i], style: const TextStyle(fontSize: 12)),
                onPressed: () => _send(prompts[i]),
              ),
            ),
          ),

          const SizedBox(height: 8),

          // محادثة المساعد
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 48,
                            color: AppColors.primary.withValues(alpha: 0.45),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            isEn
                                ? 'Ask me anything about your attendance, late arrivals, leave balance, holidays, or type "tomorrow off"!'
                                : 'اسألني أي سؤال عن حضورك أو تأخيرك أو ساعات العمل أو الإجازات الرسمية أو فحص الإشعارات، أو اكتب «بكرة إجازة»!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.5,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) {
                      final m = _messages[i];
                      final scheme = Theme.of(context).colorScheme;
                      return Align(
                        alignment: m.isUser
                            ? AlignmentDirectional.centerEnd
                            : AlignmentDirectional.centerStart,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.82,
                          ),
                          decoration: BoxDecoration(
                            color: m.isUser
                                ? AppColors.primary
                                : (m.actionExecuted
                                      ? AppColors.success.withValues(
                                          alpha: 0.14,
                                        )
                                      : scheme.surfaceContainerHighest),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: SelectableText(
                            m.text,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: m.isUser ? Colors.white : scheme.onSurface,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),

          // شريط الكتابة
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: InputDecoration(
                        hintText: isEn
                            ? 'Ask Basmati AI...'
                            : 'اسأل مساعد بصمتي...',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _thinking ? null : () => _send(_inputCtrl.text),
                    style: FilledButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: const EdgeInsets.all(14),
                    ),
                    child: const Icon(Icons.send_rounded, size: 20),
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
