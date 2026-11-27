import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:yaniv/ad_consent.dart';
import 'package:yaniv/ad_helper.dart';
import 'package:yaniv/app_names.dart';
import 'package:yaniv/player.dart';

import 'game_share/game_snapshot.dart';
import 'game_share/scan_game_qr_screen.dart';

import 'game_history_screen.dart';
import 'game_screen.dart';
import 'legal/privacy_policy_screen.dart';
import 'rule_examples_screen.dart';
import 'saved_match.dart';
import 'scoring_rules.dart';

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  SetupScreenState createState() => SetupScreenState();
}

class SetupScreenState extends State<SetupScreen> {
  final List<TextEditingController> _playerControllers = [];
  final List<FocusNode> _playerFocusNodes = [];
  final TextEditingController _endScoreController = TextEditingController(
    text: '124',
  );
  final TextEditingController _callScoreController = TextEditingController(
    text: '5',
  );
  bool halvingRuleEnabled = true;
  bool winnerHalfPreviousScoreRule = true;

  bool asafPenaltyRuleEnabled = true;
  bool penaltyOnTieRuleEnabled = true;
  final TextEditingController _penaltyScoreController = TextEditingController(
    text: '30',
  );
  final TextEditingController _newPlayerJoinPenaltyController =
      TextEditingController(text: '10');

  BannerAd? _bannerAd;
  InterstitialAd? _interstitialAd;
  GameSnapshot? _pausedMatch;

  @override
  void dispose() {
    _bannerAd?.dispose();
    _interstitialAd?.dispose();
    for (var node in _playerFocusNodes) {
      node.dispose();
    }
    _endScoreController.dispose();
    _callScoreController.dispose();
    _penaltyScoreController.dispose();
    _newPlayerJoinPenaltyController.dispose();
    for (var controller in _playerControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _addPlayerField({bool requestFocus = true}) {
    final focusNode = FocusNode();
    setState(() {
      _playerControllers.add(TextEditingController());
      _playerFocusNodes.add(focusNode);
    });

    if (requestFocus) {
      Future.delayed(const Duration(milliseconds: 100), () {
        if (focusNode.canRequestFocus) {
          focusNode.requestFocus();
        }
      });
    }
  }

  void _removePlayerField(int index) {
    setState(() {
      _playerControllers[index].dispose();
      _playerFocusNodes[index].dispose();
      _playerControllers.removeAt(index);
      _playerFocusNodes.removeAt(index);
    });
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) {
        newIndex -= 1;
      }
      final controller = _playerControllers.removeAt(oldIndex);
      _playerControllers.insert(newIndex, controller);
      final focusNode = _playerFocusNodes.removeAt(oldIndex);
      _playerFocusNodes.insert(newIndex, focusNode);
    });
  }

  void _loadInterstitialAd() {
    if (!AdHelper.supportsAds) return;

    InterstitialAd.load(
      adUnitId: AdHelper.interstitialNavId,
      request: AdConsent.adRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitialAd = ad;
        },
        onAdFailedToLoad: (err) {
          debugPrint('InterstitialAd failed to load: ${err.message}');
          _interstitialAd = null;
        },
      ),
    );
  }

  Future<void> _startGame() async {
    final players = _playerControllers
        .where((c) => c.text.trim().isNotEmpty)
        .map((c) => Player(c.text.trim()))
        .toList();

    if (players.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("Add at least 2 players to start"),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    // Validation for unique player names
    final nameSet = <String>{};
    for (var player in players) {
      final normalizedName = player.name.toLowerCase();
      if (nameSet.contains(normalizedName)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Duplicate player name found: ${player.name}"),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
        return;
      }
      nameSet.add(normalizedName);
    }

    final endScore = parseTargetScore(_endScoreController.text);

    final callScoreErrorText = callScoreSetupError(_callScoreController.text);
    if (callScoreErrorText != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(callScoreErrorText),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    final targetError = targetScoreError(endScore);
    if (targetError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(targetError),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    if (_pausedMatch != null) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'This replaces the paused match.',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('NO'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'YES',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
      await SavedMatch.clear();
      if (!mounted) return;
      setState(() => _pausedMatch = null);
    }

    if (_interstitialAd != null) {
      _interstitialAd!.fullScreenContentCallback = FullScreenContentCallback(
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          _navigateToGame(players, endScore);
        },
        onAdFailedToShowFullScreenContent: (ad, err) {
          ad.dispose();
          _navigateToGame(players, endScore);
        },
      );
      _interstitialAd!.show();
    } else {
      _navigateToGame(players, endScore);
    }
  }

  void _navigateToGame(List<Player> players, int endScore) {
    _pushGame(
      GameScreen(
        players: players,
        endScore: endScore,
        callScore: parseCallScore(_callScoreController.text),
        halvingRuleEnabled: halvingRuleEnabled,
        winnerHalfPreviousScoreRule: winnerHalfPreviousScoreRule,
        asafPenaltyRuleEnabled: asafPenaltyRuleEnabled,
        penaltyOnTieRuleEnabled: penaltyOnTieRuleEnabled,
        penaltyScore: int.tryParse(_penaltyScoreController.text) ?? 30,
        newPlayerJoinPenalty:
            int.tryParse(_newPlayerJoinPenaltyController.text) ?? 10,
      ),
    );
  }

  void _navigateToImportedGame(GameSnapshot snapshot) {
    _pushGame(
      GameScreen(
        players: [
          for (final p in snapshot.players)
            Player(p.name, joinedAtRound: p.joinedAtRound),
        ],
        initialRoundHistory: snapshot.roundHistory,
        endScore: snapshot.rules.endScore,
        callScore: snapshot.rules.callScore,
        halvingRuleEnabled: snapshot.rules.halvingRuleEnabled,
        winnerHalfPreviousScoreRule: snapshot.rules.winnerHalfPreviousScoreRule,
        asafPenaltyRuleEnabled: snapshot.rules.asafPenaltyRuleEnabled,
        penaltyOnTieRuleEnabled: snapshot.rules.penaltyOnTieRuleEnabled,
        penaltyScore: snapshot.rules.penaltyScore,
        newPlayerJoinPenalty: snapshot.rules.newPlayerJoinPenalty,
      ),
    );
  }

  void _pushGame(Widget screen) {
    Navigator.push<Object?>(
      context,
      MaterialPageRoute(builder: (_) => screen),
    ).then((result) {
      if (!mounted) return;
      _loadInterstitialAd();
      if (result is List<String>) {
        setState(() => _pausedMatch = null);
        _showCompletedTable(result);
      } else {
        _refreshPausedMatch();
      }
    });
  }

  Future<void> _restoreOnLaunch() async {
    final saved = await SavedMatch.load();
    if (!mounted) return;
    if (saved != null) {
      setState(() => _pausedMatch = saved);
      return;
    }
    final table = await SavedMatch.loadTable();
    if (!mounted || table == null) return;
    setState(() {
      _pausedMatch = null;
      _setPlayerNames(table.names);
      _copyRules(table.rules);
    });
  }

  Future<void> _refreshPausedMatch() async {
    final saved = await SavedMatch.load();
    if (!mounted) return;
    setState(() => _pausedMatch = saved);
  }

  Future<void> _showCompletedTable(List<String> names) async {
    final table = await SavedMatch.loadTable();
    if (!mounted) return;
    setState(() {
      _pausedMatch = null;
      _setPlayerNames(names);
      if (table != null) _copyRules(table.rules);
    });
  }

  void _setPlayerNames(List<String> names) {
    final filled = [
      for (final name in names)
        if (name.trim().isNotEmpty) name.trim(),
    ];
    while (_playerControllers.length < filled.length) {
      _playerControllers.add(TextEditingController());
      _playerFocusNodes.add(FocusNode());
    }
    while (_playerControllers.length > filled.length &&
        _playerControllers.length > 2) {
      _playerControllers.removeLast().dispose();
      _playerFocusNodes.removeLast().dispose();
    }
    for (var i = 0; i < _playerControllers.length; i++) {
      _playerControllers[i].text = i < filled.length ? filled[i] : '';
    }
  }

  void _copyRules(ScoringRules rules) {
    _endScoreController.text = '${rules.endScore}';
    _callScoreController.text = '${rules.callScore}';
    _penaltyScoreController.text = '${rules.penaltyScore}';
    _newPlayerJoinPenaltyController.text = '${rules.newPlayerJoinPenalty}';
    halvingRuleEnabled = rules.halvingRuleEnabled;
    winnerHalfPreviousScoreRule = rules.winnerHalfPreviousScoreRule;
    asafPenaltyRuleEnabled = rules.asafPenaltyRuleEnabled;
    penaltyOnTieRuleEnabled = rules.penaltyOnTieRuleEnabled;
  }

  @override
  void initState() {
    super.initState();
    _addPlayerField(); // This one will get focus
    _addPlayerField(requestFocus: false);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreOnLaunch();
      _prepareAdsThenLoad();
    });
  }

  Future<void> _prepareAdsThenLoad() async {
    final ready = await AdHelper.prepareAdsIfNeeded(
      isMobile: Platform.isAndroid || Platform.isIOS,
      isRelease: kReleaseMode,
    );
    if (!mounted || !ready) return;

    BannerAd(
      adUnitId: AdHelper.bannerAnchoredId,
      request: AdConsent.adRequest(),
      size: AdSize.banner,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          setState(() {
            _bannerAd = ad as BannerAd;
          });
        },
        onAdFailedToLoad: (ad, err) {
          debugPrint('Failed to load a banner ad: ${err.message}');
          ad.dispose();
        },
      ),
    ).load();

    _loadInterstitialAd();
  }

  String _getHalvingMessage() {
    final score = int.tryParse(_endScoreController.text) ?? 124;
    if (score % 2 != 0) return "Total halves at specific thresholds";

    List<int> thresholds = [];
    int current = score;
    while (current > 0 && current % 2 == 0) {
      thresholds.add(current);
      current = current ~/ 2;
    }

    if (thresholds.isEmpty) return "Total halves at specific thresholds";
    if (thresholds.length == 1) return "Total halves at ${thresholds[0]}";

    final last = thresholds.removeLast();
    return "Total halves at ${thresholds.join(', ')} and $last";
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return GestureDetector(
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      behavior: HitTestBehavior.translucent,
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        resizeToAvoidBottomInset: true,
        bottomNavigationBar: keyboardOpen
            ? null
            : SafeArea(
                top: false,
                child: ColoredBox(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildStartMatchButton(colorScheme),
                        if (_bannerAd != null) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: _bannerAd!.size.width.toDouble(),
                            height: _bannerAd!.size.height.toDouble(),
                            child: AdWidget(ad: _bannerAd!),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
        body: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverAppBar.large(
              backgroundColor: colorScheme.surface,
              surfaceTintColor: colorScheme.surface,
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF7B3FE4), Color(0xFF5015B3)],
                      ),
                    ),
                    child: Image.asset(
                      'assets/icons/yaniv_transparent.png',
                      height: 48,
                      width: 48,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(kAppBrandName),
                ],
              ),
              centerTitle: true,
              actions: [
                IconButton(
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  tooltip: "Join via QR",
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ScanGameQrScreen(
                          onImported: (snapshot) {
                            Navigator.pop(context);
                            _navigateToImportedGame(snapshot);
                          },
                        ),
                      ),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.history_rounded),
                  tooltip: 'Game history',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const GameHistoryScreen(),
                      ),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.privacy_tip_outlined),
                  tooltip: 'Privacy Policy',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PrivacyPolicyScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 8),
              ],
            ),
            if (_pausedMatch != null)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                sliver: SliverToBoxAdapter(
                  child: _buildPausedMatchCard(colorScheme),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    _buildSectionHeader(
                      context,
                      "PLAYERS",
                      Icons.people_alt_rounded,
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              sliver: SliverReorderableList(
                itemCount: _playerControllers.length,
                onReorderItem: _onReorder,
                itemBuilder: (context, i) {
                  return ReorderableDelayedDragStartListener(
                    key: ValueKey(_playerControllers[i]),
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Material(
                        type: MaterialType.transparency,
                        child: Container(
                          decoration: BoxDecoration(
                            color: colorScheme.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: colorScheme.primary.withValues(
                                alpha: 0.08,
                              ),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.02),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              const SizedBox(width: 16),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary.withValues(
                                    alpha: 0.08,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  "${i + 1}",
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _playerControllers[i],
                                  focusNode: _playerFocusNodes[i],
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 16,
                                  ),
                                  textInputAction:
                                      i == _playerControllers.length - 1
                                      ? TextInputAction.done
                                      : TextInputAction.next,
                                  onSubmitted: (_) {
                                    if (i < _playerControllers.length - 1) {
                                      _playerFocusNodes[i + 1].requestFocus();
                                    }
                                  },
                                  decoration: const InputDecoration(
                                    hintText: "Enter name...",
                                    fillColor: Colors.transparent,
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 18,
                                    ),
                                  ),
                                ),
                              ),
                              if (_playerControllers.length > 2)
                                IconButton(
                                  onPressed: () => _removePlayerField(i),
                                  icon: const Icon(
                                    Icons.remove_circle_outline_rounded,
                                    size: 22,
                                    color: Colors.redAccent,
                                  ),
                                ),
                              const Icon(
                                Icons.drag_indicator_rounded,
                                color: Colors.black12,
                              ),
                              const SizedBox(width: 8),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(24, 12, 24, keyboardOpen ? 24 : 40),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  InkWell(
                    onTap: _addPlayerField,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.3),
                          style: BorderStyle.solid,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_circle_outline_rounded,
                            size: 20,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            "ADD NEW PLAYER",
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                              color: colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 48),
                  _buildSectionHeader(
                    context,
                    "MATCH SETTINGS",
                    Icons.tune_rounded,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: colorScheme.primary.withValues(alpha: 0.1),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: colorScheme.primary.withValues(alpha: 0.03),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "TARGET SCORE",
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                            color: colorScheme.primary.withValues(alpha: 0.5),
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _endScoreController,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 42,
                                  letterSpacing: -2,
                                ),
                                onChanged: (val) => setState(() {}),
                                decoration: const InputDecoration(
                                  fillColor: Colors.transparent,
                                  contentPadding: EdgeInsets.zero,
                                  suffixText: "PTS",
                                  suffixStyle: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black26,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: ['100', '124', '150', '200'].map((val) {
                              final isSelected =
                                  _endScoreController.text == val;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(val),
                                  selected: isSelected,
                                  onSelected: (selected) {
                                    if (selected) {
                                      setState(
                                        () => _endScoreController.text = val,
                                      );
                                    }
                                  },
                                  labelStyle: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? Colors.white
                                        : colorScheme.primary,
                                  ),
                                  selectedColor: colorScheme.primary,
                                  backgroundColor: colorScheme.primary
                                      .withValues(alpha: 0.05),
                                  side: BorderSide.none,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  showCheckmark: false,
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 20),
                        _buildFancyInput(
                          context,
                          "Call Score",
                          "Highest hand that can call Yaniv",
                          Icons.front_hand_rounded,
                          _callScoreController,
                        ),
                        const Divider(height: 48),
                        Text(
                          "ACTIVE RULES",
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                            color: colorScheme.primary.withValues(alpha: 0.5),
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const RuleExamplesScreen(),
                                ),
                              );
                            },
                            child: const Text(
                              'SEE EXAMPLES',
                              style: TextStyle(fontWeight: FontWeight.w900),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildFancySwitch(
                          context,
                          "Halving Logic",
                          _getHalvingMessage(),
                          Icons.auto_awesome_rounded,
                          halvingRuleEnabled,
                          (val) => setState(() => halvingRuleEnabled = val),
                        ),
                        const SizedBox(height: 16),
                        _buildFancySwitch(
                          context,
                          "Winner Bonus",
                          "Round winner halves their previous score",
                          Icons.workspace_premium_rounded,
                          winnerHalfPreviousScoreRule,
                          (val) =>
                              setState(() => winnerHalfPreviousScoreRule = val),
                        ),
                        const SizedBox(height: 16),
                        _buildFancyInput(
                          context,
                          "Joining Penalty",
                          "Penalty added to the current highest score for new players",
                          Icons.person_add_rounded,
                          _newPlayerJoinPenaltyController,
                        ),
                        const SizedBox(height: 16),
                        _buildFancySwitch(
                          context,
                          "Asaf Penalties",
                          "Penalty points for failed Yaniv calls",
                          Icons.gavel_rounded,
                          asafPenaltyRuleEnabled,
                          (val) => setState(() => asafPenaltyRuleEnabled = val),
                        ),
                        const SizedBox(height: 16),
                        if (asafPenaltyRuleEnabled) ...[
                          const SizedBox(height: 24),
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: colorScheme.primary.withValues(
                                alpha: 0.03,
                              ),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: colorScheme.primary.withValues(
                                  alpha: 0.05,
                                ),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildFancySwitch(
                                  context,
                                  "Tie Penalty",
                                  "Penalize even on an exact tie",
                                  Icons.equalizer_rounded,
                                  penaltyOnTieRuleEnabled,
                                  (val) => setState(
                                    () => penaltyOnTieRuleEnabled = val,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                TextField(
                                  controller: _penaltyScoreController,
                                  enabled: penaltyOnTieRuleEnabled,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: "Penalty Points",
                                    fillColor: Colors.white,
                                    prefixIcon: Icon(
                                      Icons.warning_amber_rounded,
                                      size: 20,
                                      color: colorScheme.primary,
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: colorScheme.primary.withValues(
                                          alpha: 0.1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (keyboardOpen) ...[
                    const SizedBox(height: 24),
                    _buildStartMatchButton(colorScheme),
                    SizedBox(height: MediaQuery.paddingOf(context).bottom + 16),
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPausedMatchCard(ColorScheme colorScheme) {
    final saved = _pausedMatch;
    if (saved == null) return const SizedBox.shrink();
    final totals = matchTotals(saved);
    final rounds = saved.roundHistory.length;
    final roundLabel = rounds == 0
        ? 'No rounds yet'
        : rounds == 1
        ? '1 round'
        : '$rounds rounds';
    var lowestScore = 0;
    final played = <int>[];
    for (var i = 0; i < saved.players.length; i++) {
      if (saved.players[i].joinedAtRound >= rounds) continue;
      played.add(i);
      if (played.length == 1 || totals[i] < lowestScore) {
        lowestScore = totals[i];
      }
    }
    final leading = {
      for (final index in played)
        if (totals[index] == lowestScore) index,
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colorScheme.primary, const Color(0xFF311B92)],
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.primary.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'MATCH IN PROGRESS',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            roundLabel,
            style: const TextStyle(
              color: Colors.white70,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < saved.players.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      saved.players[i].name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (leading.contains(i)) ...[
                    const Icon(
                      Icons.auto_awesome_rounded,
                      color: Colors.amber,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    '${totals[i]}',
                    style: TextStyle(
                      color: leading.contains(i) ? Colors.amber : Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => _navigateToImportedGame(saved),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF311B92),
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'CONTINUE',
                style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStartMatchButton(ColorScheme colorScheme) {
    return ElevatedButton(
      onPressed: _startGame,
      style: ElevatedButton.styleFrom(
        minimumSize: const Size.fromHeight(0),
        padding: const EdgeInsets.symmetric(vertical: 18),
        backgroundColor: colorScheme.primary,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            "START NEW MATCH",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
            ),
          ),
          SizedBox(width: 12),
          Icon(Icons.play_arrow_rounded, size: 24),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    BuildContext context,
    String title,
    IconData icon,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 16, color: colorScheme.primary),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
            color: colorScheme.primary.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }

  Widget _buildFancySwitch(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: value
                    ? colorScheme.primary.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                size: 20,
                color: value ? colorScheme.primary : Colors.black26,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: value ? Colors.black87 : Colors.black45,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: value ? Colors.black54 : Colors.black38,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: colorScheme.primary,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFancyInput(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    TextEditingController controller,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: colorScheme.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 60,
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                fillColor: colorScheme.primary.withValues(alpha: 0.05),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: colorScheme.primary.withValues(alpha: 0.1),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: colorScheme.primary),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
