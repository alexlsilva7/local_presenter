import 'package:flutter/material.dart';

import '../../../domain/entities/audience_navigation.dart';
import '../presenter_view_model.dart';
import 'appearance_settings_panel.dart';
import 'laser_settings_dialog.dart';
import 'network_settings_panel.dart';

enum SettingsSection { appearance, audience, network, laser }

class PresenterSettingsDialog extends StatelessWidget {
  const PresenterSettingsDialog({
    super.key,
    required this.viewModel,
    required this.initialSection,
    required this.onStopSharing,
  });

  final PresenterViewModel viewModel;
  final SettingsSection initialSection;
  final VoidCallback onStopSharing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 540),
        child: SizedBox(
          width: 600,
          height: 540,
          child: DefaultTabController(
            length: SettingsSection.values.length,
            initialIndex: initialSection.index,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Configurações',
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fechar configurações',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelPadding: EdgeInsets.symmetric(horizontal: 17),
                  tabs: [
                    Tab(text: 'Aparência'),
                    Tab(text: 'Alunos'),
                    Tab(text: 'Rede'),
                    Tab(text: 'Laser'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _SettingsTabScrollable(
                        child: ListenableBuilder(
                          listenable: viewModel,
                          builder: (context, _) => Column(
                            children: [
                              SwitchListTile(
                                title: const Text('Modo sala escura'),
                                value: viewModel.panelDark,
                                onChanged: viewModel.canChangePanelDark
                                    ? viewModel.setPanelDark
                                    : null,
                              ),
                              AppearanceSettingsPanel(
                                current: viewModel.appearance,
                                onApply: viewModel.canChangeAppearance
                                    ? viewModel.setAppearance
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                      _SettingsTabScrollable(
                        child: ListenableBuilder(
                          listenable: viewModel,
                          builder: (context, _) => _AudienceSettingsPanel(
                            selected: viewModel.snapshot.navigation,
                            onSelect: viewModel.setAudienceNavigation,
                            allowSlideDownload: viewModel.allowSlideDownload,
                            onAllowSlideDownloadChanged:
                                viewModel.setAllowSlideDownload,
                          ),
                        ),
                      ),
                      _SettingsTabScrollable(
                        child: ListenableBuilder(
                          listenable: viewModel,
                          builder: (context, _) => NetworkSettingsPanel(
                            addresses: viewModel.addresses,
                            address: viewModel.address,
                            url: viewModel.url,
                            running: viewModel.isSharing,
                            refreshResult: () {
                              if (viewModel.warning?.startsWith(
                                    'Não foi possível consultar a rede:',
                                  ) ==
                                  true) {
                                return 'Não foi possível atualizar as redes. Tente novamente.';
                              }
                              if (viewModel.addresses.isEmpty) {
                                return 'Busca concluída. Nenhuma rede local encontrada.';
                              }
                              return null;
                            },
                            onSelect: viewModel.selectAddress,
                            onRefresh: viewModel.refreshNetwork,
                            onStop: () {
                              Navigator.pop(context);
                              onStopSharing();
                            },
                          ),
                        ),
                      ),
                      _SettingsTabScrollable(
                        child: ListenableBuilder(
                          listenable: viewModel,
                          builder: (context, _) => LaserSettingsPanel(
                            settings: viewModel.laserSettings,
                            onSave: viewModel.saveLaserSettings,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AudienceSettingsPanel extends StatelessWidget {
  const _AudienceSettingsPanel({
    required this.selected,
    required this.onSelect,
    required this.allowSlideDownload,
    required this.onAllowSlideDownloadChanged,
  });

  final AudienceNavigation selected;
  final ValueChanged<AudienceNavigation> onSelect;
  final bool allowSlideDownload;
  final ValueChanged<bool> onAllowSlideDownloadChanged;

  static const _options = {
    AudienceNavigation.live: (
      'Somente ao vivo',
      'Os alunos acompanham o slide que você está mostrando.',
    ),
    AudienceNavigation.review: (
      'Revisar até onde a aula chegou',
      'Os alunos podem voltar aos slides já apresentados.',
    ),
    AudienceNavigation.free: (
      'Navegação livre',
      'Os alunos podem abrir qualquer slide da apresentação.',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Navegação dos alunos', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        const Text(
          'Escolha quais slides os alunos podem acessar. A mudança vale na hora.',
        ),
        const SizedBox(height: 12),
        RadioGroup<AudienceNavigation>(
          groupValue: selected,
          onChanged: (value) {
            if (value != null) onSelect(value);
          },
          child: Column(
            children: [
              for (final MapEntry(key: mode, value: (title, description))
                  in _options.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Material(
                    color: selected == mode
                        ? theme.colorScheme.primaryContainer.withAlpha(50)
                        : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: selected == mode
                            ? theme.colorScheme.primary.withAlpha(120)
                            : theme.dividerColor.withAlpha(80),
                        width: selected == mode ? 1.5 : 1,
                      ),
                    ),
                    child: RadioListTile<AudienceNavigation>(
                      value: mode,
                      selected: selected == mode,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      visualDensity: VisualDensity.compact,
                      title: Text(
                        title,
                        style: TextStyle(
                          fontWeight: selected == mode
                              ? FontWeight.w600
                              : FontWeight.normal,
                          fontSize: 13,
                        ),
                      ),
                      subtitle: Text(
                        description,
                        style: TextStyle(
                          fontSize: 12,
                          color: selected == mode
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Divider(height: 1),
        const SizedBox(height: 12),
        SwitchListTile(
          secondary: const Icon(Icons.download_outlined),
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Permitir que alunos baixem o slide atual com anotações',
          ),
          value: allowSlideDownload,
          onChanged: onAllowSlideDownloadChanged,
        ),
      ],
    );
  }
}

class _SettingsTabScrollable extends StatefulWidget {
  const _SettingsTabScrollable({required this.child});

  final Widget child;

  @override
  State<_SettingsTabScrollable> createState() => _SettingsTabScrollableState();
}

class _SettingsTabScrollableState extends State<_SettingsTabScrollable>
    with AutomaticKeepAliveClientMixin {
  final _scrollController = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.all(24),
        child: widget.child,
      ),
    );
  }
}
