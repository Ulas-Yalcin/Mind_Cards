import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/game_provider.dart';
import '../services/backup_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  double _textScale = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _textScale = context.read<GameProvider>().textScale;
  }

  Future<void> _run(Future<void> Function() operation) async {
    try {
      await operation();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('İşlem tamamlanamadı: $error')));
    }
  }

  Future<void> _export(GameProvider provider) async {
    setState(() => _busy = true);
    try {
      final path = await BackupService.saveBackup(provider);
      if (!mounted || path == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Yedek dosyası oluşturuldu.')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Yedek oluşturulamadı: $error')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(GameProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Yedeği geri yükle'),
        content: const Text(
          'Yedekteki ve mevcut destedeki aynı kelimeler birleştirilirken '
          'tekrar edenler atlanacak. Devam edilsin mi?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Dosya seç'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      final count = await BackupService.pickAndRestore(provider);
      if (!mounted || count == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$count kart yedekten geri yüklendi.')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Yedek geri yüklenemedi: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<GameProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _sectionTitle(context, 'Görünüm'),
            _switchTile(
              title: 'Karanlık tema',
              subtitle: 'Uygulamanın renk görünümünü değiştirir.',
              value: provider.isDarkMode,
              onChanged: (value) => _run(() => provider.setDarkMode(value)),
            ),
            ListTile(
              title: const Text('Kart yazı boyutu'),
              subtitle: Slider(
                min: 0.85,
                max: 1.3,
                divisions: 9,
                value: _textScale,
                label: '${(_textScale * 100).round()}%',
                onChanged: (value) => setState(() => _textScale = value),
                onChangeEnd: (value) =>
                    _run(() => provider.setTextScale(value)),
              ),
            ),
            _sectionTitle(context, 'Çalışma tercihleri'),
            _switchTile(
              title: 'Ters yönde çalış',
              subtitle: 'Ön yüzde anlam, arka yüzde kelime gösterir.',
              value: provider.reverseCards,
              onChanged: (value) => _run(() => provider.setReverseCards(value)),
            ),
            _switchTile(
              title: 'Kart çevrilince seslendir',
              subtitle: 'Ön yüzdeki kelimenin telaffuzunu otomatik oynatır.',
              value: provider.speakOnFlip,
              onChanged: (value) => _run(() => provider.setSpeakOnFlip(value)),
            ),
            _switchTile(
              title: 'Kart istatistiklerini göster',
              subtitle: 'Bilinen ve tekrar edilmesi gereken sayıları gösterir.',
              value: provider.showCardStats,
              onChanged: (value) =>
                  _run(() => provider.setShowCardStats(value)),
            ),
            _switchTile(
              title: 'Yüklenme tarihlerini göster',
              value: provider.showCardDates,
              onChanged: (value) =>
                  _run(() => provider.setShowCardDates(value)),
            ),
            _switchTile(
              title: 'Almanca artikel rozetlerini göster',
              value: provider.showArticles,
              onChanged: (value) => _run(() => provider.setShowArticles(value)),
            ),
            _switchTile(
              title: 'Kaydırma animasyonları',
              value: provider.animationsEnabled,
              onChanged: (value) =>
                  _run(() => provider.setAnimationsEnabled(value)),
            ),
            _switchTile(
              title: 'Dokunsal geri bildirim',
              subtitle: 'Kartları kaydırırken kısa titreşim kullanır.',
              value: provider.hapticsEnabled,
              onChanged: (value) =>
                  _run(() => provider.setHapticsEnabled(value)),
            ),
            _sectionTitle(context, 'Yedekleme ve veri'),
            ListTile(
              leading: const Icon(Icons.file_upload_outlined),
              title: const Text('Tüm kartları dışa aktar'),
              subtitle: const Text('JSON biçiminde yedek oluşturur.'),
              onTap: _busy ? null : () => _export(provider),
            ),
            ListTile(
              leading: const Icon(Icons.settings_backup_restore),
              title: const Text('Yedekten geri yükle'),
              subtitle: const Text('JSON yedeğindeki yeni kartları ekler.'),
              onTap: _busy ? null : () => _restore(provider),
            ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _switchTile({
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile.adaptive(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      value: value,
      onChanged: _busy ? null : onChanged,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
    );
  }
}
