import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  runApp(const Game2048App());
}

enum MoveDirection { up, down, left, right }

class Game2048App extends StatefulWidget {
  const Game2048App({super.key});

  @override
  State<Game2048App> createState() => _Game2048AppState();
}

class _Game2048AppState extends State<Game2048App> {
  Locale _locale = AppLocalizations.supportedLocales.first;

  void _setLocale(Locale locale) {
    setState(() {
      _locale = locale;
    });
  }

  @override
  Widget build(BuildContext context) {
    final baseTextTheme = ThemeData.dark().textTheme;
    final textTheme = GoogleFonts.spaceGroteskTextTheme(baseTextTheme);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: _locale,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      localeResolutionCallback: (locale, supportedLocales) {
        if (locale == null) return supportedLocales.first;
        return supportedLocales.firstWhere(
          (supported) => supported.languageCode == locale.languageCode,
          orElse: () => supportedLocales.first,
        );
      },
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF4CD0C8),
          secondary: Color(0xFFFFB86C),
          background: Color(0xFF0A0C1A),
          surface: Color(0xFF101327),
        ),
        scaffoldBackgroundColor: const Color(0xFF0A0C1A),
        popupMenuTheme: PopupMenuThemeData(
          color: const Color(0xFF12162F),
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: GoogleFonts.spaceGrotesk(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
          elevation: 12,
        ),
        textTheme: textTheme,
      ),
      home: GamePage(
        currentLocale: _locale,
        onLocaleChanged: _setLocale,
      ),
    );
  }
}

class GamePage extends StatefulWidget {
  const GamePage({super.key, required this.currentLocale, required this.onLocaleChanged});

  final Locale currentLocale;
  final ValueChanged<Locale> onLocaleChanged;

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> with TickerProviderStateMixin {
  int _size = 4; // Dynamic board size
  final Random _rng = Random();
  final FocusNode _focusNode = FocusNode();
  late AudioPlayer audioPlayer;

  late List<List<int>> _grid;
  late List<List<int>> _previousGrid;
  int _score = 0;
  int _best = 0;
  int _bestLevel = 1;
  bool _lost = false;
  bool _audioEnabled = !kIsWeb;
  bool _gameStarted = false;
  late AnimationController _moveController;
  
  // Level system
  int _currentLevel = 1;
  int _targetTile = 128; // First level target
  bool _showVictory = false;

  @override
  void initState() {
    super.initState();
    audioPlayer = AudioPlayer();
    _moveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _initializeEmptyBoard();
    // Keep keyboard focus for desktop testing.
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusNode.requestFocus());
  }

  @override
  void dispose() {
    audioPlayer.dispose();
    _moveController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startNewGame() {
    _gameStarted = true;
    _bestLevel = max(_bestLevel, _currentLevel);
    _currentLevel = 1;
    _targetTile = _getTargetTile();
    _updateBoardSize();
    _startLevelBoard(resetScore: true);
  }

  void _initializeEmptyBoard() {
    _grid = List.generate(_size, (_) => List<int>.filled(_size, 0));
    _previousGrid = List.generate(_size, (r) => List<int>.from(_grid[r]));
    _score = 0;
    _lost = false;
    _showVictory = false;
    _gameStarted = false;
    _moveController.value = 1.0;
    setState(() {});
  }

  void _startLevelBoard({bool resetScore = false}) {
    _grid = List.generate(_size, (_) => List<int>.filled(_size, 0));
    _previousGrid = List.generate(_size, (r) => List<int>.from(_grid[r]));
    if (resetScore) {
      _score = 0;
    }
    _lost = false;
    _showVictory = false;
    _spawnTile();
    _spawnTile();
    _moveController.value = 1.0;
    setState(() {});
  }

  void _enableAudioIfNeeded() {
    if (!_audioEnabled) {
      _audioEnabled = true;
    }
  }
  
  // Get spawn probabilities based on level
  Map<int, double> _getSpawnProbabilities() {
    if (_currentLevel <= 3) {
      return {2: 0.9, 4: 0.1}; // 90% 2s, 10% 4s
    } else if (_currentLevel <= 6) {
      return {2: 0.7, 4: 0.2, 8: 0.1}; // Add occasional 8s
    } else if (_currentLevel <= 9) {
      return {2: 0.5, 4: 0.3, 8: 0.15, 16: 0.05}; // Add 8s and 16s
    } else {
      return {2: 0.4, 4: 0.3, 8: 0.2, 16: 0.08, 32: 0.02}; // Higher difficulty
    }
  }
  
  // Update board size based on level
  void _updateBoardSize() {
    if (_currentLevel <= 6) {
      _size = 4;
    } else if (_currentLevel <= 9) {
      _size = 5;
    } else {
      _size = 6;
    }
  }
  
  // Calculate target tile for current level
  int _getTargetTile() {
    if (_currentLevel == 1) return 128;
    if (_currentLevel == 2) return 256;
    if (_currentLevel == 3) return 512;
    if (_currentLevel == 4) return 1024;
    if (_currentLevel == 5) return 2048;
    if (_currentLevel == 6) return 4096;
    if (_currentLevel >= 7) return 2048 * (1 << (_currentLevel - 5));
    return 2048;
  }
  
  // Check if player reached target and level up
  void _checkLevelUp() {
    bool hasTarget = false;
    for (var row in _grid) {
      for (var val in row) {
        if (val >= _targetTile) {
          hasTarget = true;
          break;
        }
      }
      if (hasTarget) break;
    }
    
    if (hasTarget && !_showVictory) {
      _showVictory = true;
      _playLevelUpSound();
      
      Future.delayed(const Duration(milliseconds: 800), () {
        setState(() {
          _bestLevel = max(_bestLevel, _currentLevel);
          _currentLevel++;
          _targetTile = _getTargetTile();
          _updateBoardSize();
          _startLevelBoard();
        });
      });
    }
  }

  void _spawnTile() {
    final empties = <Point<int>>[];
    for (int r = 0; r < _size; r++) {
      for (int c = 0; c < _size; c++) {
        if (_grid[r][c] == 0) {
          empties.add(Point(r, c));
        }
      }
    }
    if (empties.isEmpty) return;
    final choice = empties[_rng.nextInt(empties.length)];
    
    // Use spawn probabilities based on level
    final probs = _getSpawnProbabilities();
    final rand = _rng.nextDouble();
    double cumulative = 0.0;
    int spawnValue = 2;
    
    for (var entry in probs.entries) {
      cumulative += entry.value;
      if (rand < cumulative) {
        spawnValue = entry.key;
        break;
      }
    }
    
    _grid[choice.x][choice.y] = spawnValue;
    _playSpawnSound();
  }

  void _performMove(MoveDirection direction) {
    if (!_gameStarted) return;
    final result = _move(direction);
    if (!result.changed) {
      _playInvalidMoveSound();
      return;
    }

    _playRandomSlideSound();
    if (result.gained > 0) {
      _playMergeSoundForValue(result.gained);
      _checkMilestone(result.gained);
    }
    _previousGrid = List.generate(_size, (r) => List<int>.from(_grid[r]));
    _score += result.gained;
    _best = max(_best, _score);
    _spawnTile();
    _lost = !_hasMoves();
    
    if (_lost) {
      _bestLevel = max(_bestLevel, _currentLevel);
      _playGameOverSound();
    } else {
      _checkLevelUp();
    }
    
    _moveController.forward(from: 0.0).then((_) {
      setState(() {});
    });
  }

  void _checkMilestone(int mergeValue) {
    if (mergeValue >= 2048) {
      _playMilestoneSound(2048);
    } else if (mergeValue >= 1024) {
      _playMilestoneSound(1024);
    } else if (mergeValue >= 512) {
      _playMilestoneSound(512);
    } else if (mergeValue >= 256) {
      _playMilestoneSound(256);
    }
  }

  void _playRandomSlideSound() {
    if (!_audioEnabled) return;
    try {
      final slides = ['sounds/slide1.wav', 'sounds/slide2.wav', 'sounds/slide3.wav', 'sounds/slide4.wav'];
      final random = Random().nextInt(slides.length);
      _safePlay(AssetSource(slides[random]), volume: 0.25);
    } catch (e) {
      // Sound file not found
    }
  }

  void _playMergeSoundForValue(int mergeValue) {
    if (!_audioEnabled) return;
    try {
      String soundFile = 'sounds/merge_4.wav';
      
      if (mergeValue >= 2048) {
        soundFile = 'sounds/merge_2048.wav';
      } else if (mergeValue >= 1024) {
        soundFile = 'sounds/merge_1024.wav';
      } else if (mergeValue >= 512) {
        soundFile = 'sounds/merge_512.wav';
      } else if (mergeValue >= 256) {
        soundFile = 'sounds/merge_256.wav';
      } else if (mergeValue >= 128) {
        soundFile = 'sounds/merge_128.wav';
      } else if (mergeValue >= 64) {
        soundFile = 'sounds/merge_64.wav';
      } else if (mergeValue >= 32) {
        soundFile = 'sounds/merge_32.wav';
      } else if (mergeValue >= 16) {
        soundFile = 'sounds/merge_16.wav';
      } else if (mergeValue >= 8) {
        soundFile = 'sounds/merge_8.wav';
      }
      
      _safePlay(AssetSource(soundFile), volume: 0.4);
    } catch (e) {
      // Sound file not found
    }
  }

  void _playSpawnSound() {
    if (!_audioEnabled) return;
    try {
      _safePlay(AssetSource('sounds/spawn.wav'), volume: 0.2);
    } catch (e) {
      // Sound file not found
    }
  }

  void _playMilestoneSound(int milestone) {
    if (!_audioEnabled) return;
    try {
      String soundFile = 'sounds/milestone_256.wav';
      
      if (milestone >= 2048) {
        soundFile = 'sounds/milestone_2048.wav';
      } else if (milestone >= 1024) {
        soundFile = 'sounds/milestone_1024.wav';
      } else if (milestone >= 512) {
        soundFile = 'sounds/milestone_512.wav';
      }
      
      _safePlay(AssetSource(soundFile), volume: 0.5);
    } catch (e) {
      // Sound file not found
    }
  }
  
  void _playLevelUpSound() {
    if (!_audioEnabled) return;
    try {
      _safePlay(AssetSource('sounds/milestone_2048.wav'), volume: 0.6);
    } catch (e) {
      // Sound file not found
    }
  }
  
  void _playInvalidMoveSound() {
    if (!_audioEnabled) return;
    try {
      // Use a low tone for invalid move
      _safePlay(AssetSource('sounds/gameover.wav'), volume: 0.15);
    } catch (e) {
      // Sound file not found
    }
  }

  void _playGameOverSound() {
    if (!_audioEnabled) return;
    try {
      _safePlay(AssetSource('sounds/gameover.wav'), volume: 0.5);
    } catch (e) {
      // Sound file not found
    }
  }

  void _safePlay(AssetSource source, {double volume = 1.0}) {
    final future = audioPlayer.play(source, volume: volume);
    future.catchError((_) {});
  }

  MoveOutcome _move(MoveDirection direction) {
    int gained = 0;
    bool changed = false;
    final next = List.generate(_size, (r) => List<int>.from(_grid[r]));

    List<int> readLine(int index) {
      switch (direction) {
        case MoveDirection.left:
          return List<int>.from(next[index]);
        case MoveDirection.right:
          return List<int>.from(next[index].reversed);
        case MoveDirection.up:
          return List<int>.generate(_size, (i) => next[i][index]);
        case MoveDirection.down:
          return List<int>.generate(_size, (i) => next[_size - 1 - i][index]);
      }
    }

    void writeLine(int index, List<int> line) {
      switch (direction) {
        case MoveDirection.left:
          next[index] = line;
          break;
        case MoveDirection.right:
          next[index] = List<int>.from(line.reversed);
          break;
        case MoveDirection.up:
          for (int i = 0; i < _size; i++) {
            next[i][index] = line[i];
          }
          break;
        case MoveDirection.down:
          for (int i = 0; i < _size; i++) {
            next[_size - 1 - i][index] = line[i];
          }
          break;
      }
    }

    for (int i = 0; i < _size; i++) {
      final line = readLine(i);
      final merged = _mergeLine(line);
      gained += merged.gained;
      if (!listEquals(line, merged.line)) {
        changed = true;
      }
      writeLine(i, merged.line);
    }

    if (changed) {
      _grid = next;
    }
    return MoveOutcome(changed: changed, gained: gained);
  }

  LineMerge _mergeLine(List<int> line) {
    final filtered = line.where((v) => v != 0).toList();
    final merged = <int>[];
    int gained = 0;

    int i = 0;
    while (i < filtered.length) {
      if (i + 1 < filtered.length && filtered[i] == filtered[i + 1]) {
        final value = filtered[i] * 2;
        merged.add(value);
        gained += value;
        i += 2;
      } else {
        merged.add(filtered[i]);
        i += 1;
      }
    }

    while (merged.length < _size) {
      merged.add(0);
    }

    return LineMerge(line: merged, gained: gained);
  }

  bool _hasMoves() {
    for (int r = 0; r < _size; r++) {
      for (int c = 0; c < _size; c++) {
        if (_grid[r][c] == 0) return true;
        if (r + 1 < _size && _grid[r][c] == _grid[r + 1][c]) return true;
        if (c + 1 < _size && _grid[r][c] == _grid[r][c + 1]) return true;
      }
    }
    return false;
  }

  void _handlePan(DragEndDetails details) {
    _enableAudioIfNeeded();
    final velocity = details.velocity.pixelsPerSecond;
    if (velocity.distance < 160) return;
    final horizontal = velocity.dx.abs() > velocity.dy.abs();

    if (horizontal) {
      _performMove(velocity.dx > 0 ? MoveDirection.right : MoveDirection.left);
    } else {
      _performMove(velocity.dy > 0 ? MoveDirection.down : MoveDirection.up);
    }
  }

  KeyEventResult _handleKey(FocusNode _, RawKeyEvent event) {
    if (event is! RawKeyDownEvent) return KeyEventResult.ignored;
    _enableAudioIfNeeded();
    final key = event.logicalKey;

    if (!_gameStarted) {
      if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
        _startNewGame();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.keyW) {
      _performMove(MoveDirection.up);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.keyS) {
      _performMove(MoveDirection.down);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyA) {
      _performMove(MoveDirection.left);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.keyD) {
      _performMove(MoveDirection.right);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyR) {
      _startNewGame();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return Scaffold(
      body: RawKeyboardListener(
        focusNode: _focusNode,
        onKey: (event) => _handleKey(_focusNode, event),
        autofocus: true,
        child: GestureDetector(
          onPanEnd: _handlePan,
          onTap: () {
            _enableAudioIfNeeded();
            _focusNode.requestFocus();
          },
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF1A0033),  // Deep purple
                  Color(0xFF2D0052),  // Rich purple
                  Color(0xFF0F004D),  // Dark violet
                  Color(0xFF1D0A3D),  // Deep indigo
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: [0.0, 0.3, 0.6, 1.0],
              ),
            ),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeader(context),
                        const SizedBox(height: 16),
                        _buildScoresRow(context),
                        const SizedBox(height: 16),
                        Expanded(child: _buildBoard()),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 360;
        final titleBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '2048',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                    color: const Color(0xFF00D9FF),
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    shadows: [
                      Shadow(
                        offset: const Offset(0, 2),
                        blurRadius: 8,
                        color: const Color(0xFF00D9FF).withOpacity(0.4),
                      ),
                    ],
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              loc.tagline,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: const Color(0xFFFFB84D),
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        );

        final actions = Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _LanguageSelector(
              currentLocale: widget.currentLocale,
              onLocaleChanged: widget.onLocaleChanged,
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00D9FF),
                foregroundColor: const Color(0xFF0A0C1A),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                elevation: 8,
                shadowColor: const Color(0xFF00D9FF).withOpacity(0.5),
              ),
              onPressed: _startNewGame,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(loc.newGame),
            ),
          ],
        );

        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: 12),
              actions,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: titleBlock),
            actions,
          ],
        );
      },
    );
  }

  Widget _buildScoresRow(BuildContext context) {
    final loc = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 360 ? 2 : 4;
        const spacing = 8.0;
        final badgeWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            SizedBox(
              width: badgeWidth,
              child: _ScoreBadge(label: loc.levelLabel, value: _currentLevel),
            ),
            SizedBox(
              width: badgeWidth,
              child: _ScoreBadge(label: loc.targetLabel, value: _targetTile),
            ),
            SizedBox(
              width: badgeWidth,
              child: _ScoreBadge(label: loc.bestLevelLabel, value: _bestLevel),
            ),
            SizedBox(
              width: badgeWidth,
              child: _ScoreBadge(label: loc.scoreLabel, value: _score),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBoard() {
    final loc = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest.shortestSide;
        return Center(
          child: SizedBox(
            width: size,
            height: size,
            child: GlassCard(
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      color: const Color(0xFF0D001F),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.1),
                        width: 1,
                      ),
                    ),
                    child: Stack(
                      children: [
                        GridView.builder(
                          padding: const EdgeInsets.all(16),
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _size * _size,
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: _size,
                            mainAxisSpacing: _size == 6 ? 8 : 12,
                            crossAxisSpacing: _size == 6 ? 8 : 12,
                          ),
                          itemBuilder: (context, index) => _buildEmptySlot(),
                        ),
                        GridView.builder(
                          padding: const EdgeInsets.all(16),
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _size * _size,
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: _size,
                            mainAxisSpacing: _size == 6 ? 8 : 12,
                            crossAxisSpacing: _size == 6 ? 8 : 12,
                          ),
                          itemBuilder: (context, index) {
                            final r = index ~/ _size;
                            final c = index % _size;
                            final value = _grid[r][c];
                            final oldValue = _previousGrid[r][c];
                            if (value == 0) {
                              return const SizedBox.shrink();
                            }
                            return _buildAnimatedTile(value, oldValue);
                          },
                        ),
                      ],
                    ),
                  ),
                  if (!_gameStarted)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.black.withOpacity(0.55),
                              Colors.black.withOpacity(0.75),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.play_arrow_rounded,
                                  color: Color(0xFF00D9FF), size: 90),
                              const SizedBox(height: 12),
                              Text(
                                loc.readyToStart,
                                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                loc.pressStart,
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      color: Colors.white70,
                                    ),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF00D9FF),
                                  foregroundColor: const Color(0xFF0A0C1A),
                                  padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  elevation: 8,
                                  shadowColor: const Color(0xFF00D9FF).withOpacity(0.5),
                                ),
                                onPressed: _startNewGame,
                                child: Text(loc.startGame),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_lost)
                    Positioned.fill(
                      child: GestureDetector(
                        onTap: _startNewGame,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.black.withOpacity(0.7),
                                Colors.black.withOpacity(0.8),
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.sentiment_dissatisfied_rounded, 
                                  color: Color(0xFFFF3333), size: 80),
                                const SizedBox(height: 16),
                                Text(
                                  loc.noMovesLeft,
                                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        shadows: [
                                          Shadow(
                                            offset: const Offset(0, 2),
                                            blurRadius: 4,
                                            color: Colors.black.withOpacity(0.5),
                                          ),
                                        ],
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  loc.tapToRestart,
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        color: Colors.white70,
                                      ),
                                ),
                                const SizedBox(height: 14),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFFF6B35),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    elevation: 8,
                                    shadowColor: const Color(0xFFFF6B35).withOpacity(0.5),
                                  ),
                                  onPressed: _startNewGame,
                                  child: Text(loc.startOver),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_showVictory)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF00D9FF).withOpacity(0.95),
                              const Color(0xFF00B8E6).withOpacity(0.95),
                              const Color(0xFF0099CC).withOpacity(0.95),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.celebration, color: Colors.white, size: 80),
                              const SizedBox(height: 16),
                              Text(
                                loc.levelComplete(_currentLevel),
                                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      shadows: [
                                        Shadow(
                                          offset: const Offset(0, 2),
                                          blurRadius: 4,
                                          color: Colors.black.withOpacity(0.3),
                                        ),
                                      ],
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                loc.targetReached(_targetTile),
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                loc.advancingToLevel(_currentLevel + 1),
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      color: Colors.white,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAnimatedTile(int value, int oldValue) {
    final isNew = oldValue == 0 && value != 0;
    final isMerged = oldValue != 0 && value > oldValue;

    return AnimatedBuilder(
      animation: _moveController,
      builder: (context, child) {
        final t = Curves.easeOutBack.transform(_moveController.value);
        final newScale = isNew ? lerpDouble(0.4, 1.0, t)! : 1.0;
        final mergePulse = isMerged
            ? 1.0 + (0.12 * sin(_moveController.value * pi))
            : 1.0;
        final glowPulse = isNew || isMerged
            ? 0.6 + 0.4 * sin(_moveController.value * pi)
            : 0.0;

        return Transform.scale(
          scale: newScale * mergePulse,
          child: _buildTile(
            value,
            highlight: isMerged,
            glowBoost: glowPulse,
            shine: isNew || isMerged,
          ),
        );
      },
    );
  }

  Widget _buildTile(
    int value, {
    bool highlight = false,
    double glowBoost = 0.0,
    bool shine = false,
  }) {
    final isEmpty = value == 0;
    final tileStyle = _tileStyleForValue(value, _currentLevel);
    final Color color = tileStyle['main'] ?? const Color(0xFF3F5169);
    final Color? gradientEnd = tileStyle['gradient'];
    final textColor = tileStyle['textColor'] ?? Colors.white;
    
    final double fontSize;
    if (value < 100) {
      fontSize = 32;
    } else if (value < 1000) {
      fontSize = 28;
    } else {
      fontSize = 24;
    }

    // Glow intensity increases with tile value
    final glowIntensity = (value.toStringAsFixed(0).length / 7).clamp(0.0, 1.0);
    final blurRadius = 14 + (glowIntensity * 20) + (glowBoost * 18);
    final glowOpacity = (0.35 + glowIntensity * 0.3 + glowBoost * 0.35).clamp(0.0, 1.0);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        gradient: isEmpty
            ? LinearGradient(
                colors: [Colors.white.withOpacity(0.08), Colors.white.withOpacity(0.02)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : LinearGradient(
                colors: [color, gradientEnd ?? color],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: isEmpty
            ? [
                BoxShadow(
                  color: Colors.white.withOpacity(0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ]
            : [
                BoxShadow(
                  color: color.withOpacity(highlight ? glowOpacity + 0.15 : glowOpacity),
                  blurRadius: blurRadius,
                  offset: const Offset(0, 10),
                  spreadRadius: highlight ? 3 : 1,
                ),
                BoxShadow(
                  color: color.withOpacity(0.25),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                ),
              ],
        border: isEmpty
            ? Border.all(color: Colors.white.withOpacity(0.05))
            : null,
      ),
      child: Stack(
        children: [
          if (!isEmpty && shine)
            Positioned.fill(
              child: Opacity(
                opacity: (0.2 + glowBoost * 0.6).clamp(0.0, 0.8),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withOpacity(0.45),
                        Colors.white.withOpacity(0.05),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.35, 0.8],
                    ),
                  ),
                ),
              ),
            ),
          Center(
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOut,
              style: isEmpty
                  ? GoogleFonts.spaceGrotesk(
                      color: Colors.white24,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    )
                  : GoogleFonts.spaceGrotesk(
                      color: textColor as Color,
                      fontSize: fontSize,
                      fontWeight: FontWeight.w800,
                      shadows: [
                        Shadow(
                          offset: const Offset(0, 2),
                          blurRadius: 6,
                          color: Colors.black.withOpacity(0.35),
                        ),
                      ],
                    ),
              child: isEmpty ? const Text('') : Text('$value'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptySlot() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [
            Colors.white.withOpacity(0.10),
            Colors.white.withOpacity(0.03),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 10,
            offset: const Offset(0, 6),
          ),
        ],
      ),
    );
  }
}

class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.white.withOpacity(0.08),
            Colors.white.withOpacity(0.03),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF00D9FF).withOpacity(0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: const Color(0xFF00D9FF).withOpacity(0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ScoreBadge extends StatelessWidget {
  const _ScoreBadge({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF2D0052).withOpacity(0.7),
            const Color(0xFF1A0033).withOpacity(0.7),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF00D9FF).withOpacity(0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF00D9FF).withOpacity(0.2),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: const Color(0xFF00D9FF),
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.bold,
                ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            '$value',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Colors.white70,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _LanguageSelector extends StatelessWidget {
  const _LanguageSelector({required this.currentLocale, required this.onLocaleChanged});

  final Locale currentLocale;
  final ValueChanged<Locale> onLocaleChanged;

  String _labelFor(Locale locale) {
    switch (locale.languageCode) {
      case 'ru':
        return 'РУ';
      case 'hy':
        return 'ՀԱՅ';
      case 'en':
      default:
        return 'EN';
    }
  }

  String _nameFor(Locale locale) {
    switch (locale.languageCode) {
      case 'ru':
        return 'Русский';
      case 'hy':
        return 'Հայերեն';
      case 'en':
      default:
        return 'English';
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final isWindows = defaultTargetPlatform == TargetPlatform.windows;

    if (isWindows) {
      return SegmentedButton<Locale>(
        segments: AppLocalizations.supportedLocales
            .map(
              (locale) => ButtonSegment<Locale>(
                value: locale,
                label: Text(_labelFor(locale)),
              ),
            )
            .toList(),
        selected: {currentLocale},
        onSelectionChanged: (value) => onLocaleChanged(value.first),
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? const Color(0xFF00D9FF)
                : const Color(0xFF1A0033),
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? const Color(0xFF0A0C1A)
                : Colors.white,
          ),
          side: WidgetStateProperty.all(
            BorderSide(color: const Color(0xFF00D9FF).withOpacity(0.3)),
          ),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: PopupMenuButton<Locale>(
        tooltip: loc.language,
        onSelected: onLocaleChanged,
        itemBuilder: (context) => AppLocalizations.supportedLocales
            .map(
              (locale) => PopupMenuItem<Locale>(
                value: locale,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00D9FF).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFF00D9FF).withOpacity(0.35),
                        ),
                      ),
                      child: Text(
                        _labelFor(locale),
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: const Color(0xFF9FE8FF),
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _nameFor(locale),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF2D0052).withOpacity(0.7),
                const Color(0xFF1A0033).withOpacity(0.7),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF00D9FF).withOpacity(0.3),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.language, color: Color(0xFF00D9FF), size: 16),
              const SizedBox(width: 6),
              Text(
                _labelFor(currentLocale),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  static const supportedLocales = [
    Locale('en'),
    Locale('ru'),
    Locale('hy'),
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const Map<String, Map<String, String>> _values = {
    'en': {
      'appTitle': '2048 Reimagined',
      'tagline': 'Slide. Merge. Level Up.',
      'newGame': 'New Game',
      'startGame': 'Start Game',
      'readyToStart': 'Ready to start?',
      'pressStart': 'Press Start to begin',
      'noMovesLeft': 'No moves left',
      'tapToRestart': 'Tap to restart',
      'startOver': 'Start Over',
      'levelLabel': 'LEVEL',
      'targetLabel': 'TARGET',
      'bestLevelLabel': 'BEST LVL',
      'scoreLabel': 'SCORE',
      'language': 'Language',
      'levelComplete': 'Level {level} Complete!',
      'targetReached': 'Target: {target} reached!',
      'advancingToLevel': 'Advancing to Level {level}...',
    },
    'ru': {
      'appTitle': '2048: Новый уровень',
      'tagline': 'Сдвигай. Объединяй. Повышай уровень.',
      'newGame': 'Новая игра',
      'startGame': 'Начать',
      'readyToStart': 'Готовы начать?',
      'pressStart': 'Нажмите «Начать»',
      'noMovesLeft': 'Ходов не осталось',
      'tapToRestart': 'Нажмите для рестарта',
      'startOver': 'Начать заново',
      'levelLabel': 'УРОВЕНЬ',
      'targetLabel': 'ЦЕЛЬ',
      'bestLevelLabel': 'ЛУЧШ УР',
      'scoreLabel': 'СЧЁТ',
      'language': 'Язык',
      'levelComplete': 'Уровень {level} пройден!',
      'targetReached': 'Цель: {target} достигнута!',
      'advancingToLevel': 'Переход на уровень {level}...',
    },
    'hy': {
      'appTitle': '2048՝ նոր մակարդակ',
      'tagline': 'Սահեցրու։ Միացրու։ Մակարդակ բարձրացրու։',
      'newGame': 'Նոր խաղ',
      'startGame': 'Սկսել',
      'readyToStart': 'Պատրա՞ստ եք սկսել',
      'pressStart': 'Սեղմեք «Սկսել»',
      'noMovesLeft': 'Քայլեր չկան',
      'tapToRestart': 'Սեղմեք՝ վերասկսելու համար',
      'startOver': 'Սկսել նորից',
      'levelLabel': 'ՄԱԿԱՐԴԱԿ',
      'targetLabel': 'ՆՊԱՏԱԿ',
      'bestLevelLabel': 'ԼԱՎ ՄԱԿ',
      'scoreLabel': 'ՄԻԱՎՈՐ',
      'language': 'Լեզու',
      'levelComplete': 'Մակարդակ {level} ավարտված է!',
      'targetReached': 'Նպատակ {target}՝ հասած!',
      'advancingToLevel': 'Անցում դեպի մակարդակ {level}...',
    },
  };

  String _t(String key) {
    final lang = _values[locale.languageCode] ?? _values['en']!;
    return lang[key] ?? _values['en']![key] ?? key;
  }

  String _format(String key, Map<String, Object> params) {
    var text = _t(key);
    params.forEach((paramKey, value) {
      text = text.replaceAll('{$paramKey}', '$value');
    });
    return text;
  }

  String get appTitle => _t('appTitle');
  String get tagline => _t('tagline');
  String get newGame => _t('newGame');
  String get startGame => _t('startGame');
  String get readyToStart => _t('readyToStart');
  String get pressStart => _t('pressStart');
  String get noMovesLeft => _t('noMovesLeft');
  String get tapToRestart => _t('tapToRestart');
  String get startOver => _t('startOver');
  String get levelLabel => _t('levelLabel');
  String get targetLabel => _t('targetLabel');
  String get bestLevelLabel => _t('bestLevelLabel');
  String get scoreLabel => _t('scoreLabel');
  String get language => _t('language');

  String levelComplete(int level) =>
      _format('levelComplete', {'level': level});
  String targetReached(int target) =>
      _format('targetReached', {'target': target});
  String advancingToLevel(int level) =>
      _format('advancingToLevel', {'level': level});
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.supportedLocales
          .any((supported) => supported.languageCode == locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async {
    return AppLocalizations(locale);
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

class LineMerge {
  const LineMerge({required this.line, required this.gained});
  final List<int> line;
  final int gained;
}

class MoveOutcome {
  const MoveOutcome({required this.changed, required this.gained});
  final bool changed;
  final int gained;
}

const Map<int, Color> _tileColors = {
  0: Color(0xFF1A2238),
  2: Color(0xFFFFF5E6),
  4: Color(0xFFFFE8CC),
  8: Color(0xFFFFD9B3),
  16: Color(0xFFFFCB99),
  32: Color(0xFFFFC280),
  64: Color(0xFFFFB366),
  128: Color(0xFF7FE5D8),
  256: Color(0xFF5FD9D0),
  512: Color(0xFF3FCDC8),
  1024: Color(0xFF2DBFC0),
  2048: Color(0xFFFFA7D8),
  4096: Color(0xFF9D4EDD),
  8192: Color(0xFF7928CA),
};

// Base gradient colors (level shifts applied at runtime).
const Map<int, Map<String, dynamic>> _baseTileGradients = {
  0: {
    'main': Color(0xFF1A2238),
    'gradient': Color(0xFF152030),
    'textColor': Colors.white30,
  },
  2: {
    'main': Color(0xFFFFEAB0),
    'gradient': Color(0xFFFFF8DC),
    'textColor': Color(0xFF3D2817),
  },
  4: {
    'main': Color(0xFFFFD580),
    'gradient': Color(0xFFFFE4A8),
    'textColor': Color(0xFF4D3820),
  },
  8: {
    'main': Color(0xFFFFC040),
    'gradient': Color(0xFFFFD47A),
    'textColor': Color(0xFF5D4A2A),
  },
  16: {
    'main': Color(0xFFFF9D00),
    'gradient': Color(0xFFFFB84D),
    'textColor': Colors.white,
  },
  32: {
    'main': Color(0xFFFF6B35),
    'gradient': Color(0xFFFF9D6B),
    'textColor': Colors.white,
  },
  64: {
    'main': Color(0xFFFF3333),
    'gradient': Color(0xFFFF6666),
    'textColor': Colors.white,
  },
  128: {
    'main': Color(0xFF5FE3D0),
    'gradient': Color(0xFF9FEEF3),
    'textColor': Color(0xFF1A1A1A),
  },
  256: {
    'main': Color(0xFF00D9FF),
    'gradient': Color(0xFF4DFDFF),
    'textColor': Color(0xFF0A0C1A),
  },
  512: {
    'main': Color(0xFF00B8FF),
    'gradient': Color(0xFF4DD9FF),
    'textColor': Colors.white,
  },
  1024: {
    'main': Color(0xFF0099FF),
    'gradient': Color(0xFF4DB8FF),
    'textColor': Colors.white,
  },
  2048: {
    'main': Color(0xFFFF1493),
    'gradient': Color(0xFFFF69B4),
    'textColor': Colors.white,
  },
  4096: {
    'main': Color(0xFFBB00FF),
    'gradient': Color(0xFFEE82EE),
    'textColor': Colors.white,
  },
  8192: {
    'main': Color(0xFF7B00FF),
    'gradient': Color(0xFF9933FF),
    'textColor': Colors.white,
  },
};

Map<String, Color> _tileStyleForValue(int value, int level) {
  final base = _baseTileGradients[value] ?? _baseTileGradients[0]!;
  final double hueShift = ((level - 1) * 22) % 360;

  Color shift(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withHue((hsl.hue + hueShift) % 360).toColor();
  }

  final main = shift(base['main'] as Color);
  final gradient = shift(base['gradient'] as Color);

  final bool bright = main.computeLuminance() > 0.6;
  final textColor = value == 0
      ? Colors.white30
      : (bright ? const Color(0xFF1A1A1A) : Colors.white);

  return {
    'main': main,
    'gradient': gradient,
    'textColor': textColor,
  };
}

class _CornerBadge extends StatelessWidget {
  const _CornerBadge({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF00D9FF).withOpacity(0.35),
            const Color(0xFF00B8FF).withOpacity(0.25),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Colors.white70,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            '$value',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}
