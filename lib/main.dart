import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]).then((_) {
    runApp(const PrompterApp());
  });
}

class PrompterApp extends StatelessWidget {
  const PrompterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Prompteur Pro Studio',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.black,
      ),
      home: const LibraryScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

// ==========================================
// SERVICE DE RECONNAISSANCE VOCALE SÉCURISÉ (iOS)
// ==========================================
class SpeechService {
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isInitialized = false;

  Future<bool> initialize() async {
    if (_isInitialized) return true;
    try {
      _isInitialized = await _speech.initialize(
        onStatus: (status) => debugPrint('Statut reconnaissance vocale : $status'),
        onError: (error) => debugPrint('Erreur reconnaissance vocale : ${error.errorMsg}'),
      );
    } catch (e) {
      _isInitialized = false;
    }
    return _isInitialized;
  }

  Future<void> startListening({
    required Function(String text) onResultText,
    required Function() onListeningDone,
  }) async {
    bool available = await initialize();
    if (!available) return;

    if (_speech.isListening) return;

    await _speech.listen(
      onResult: (result) {
        if (result.recognizedWords.isNotEmpty) {
          debugPrint("MOTS ENTENDUS : ${result.recognizedWords}");
          onResultText(result.recognizedWords);
        }
      },
      localeId: 'fr_FR',
      listenFor: const Duration(hours: 2),
      pauseFor: const Duration(seconds: 10),
      partialResults: true,
      cancelOnError: true,
    );

    _monitorStatus(onListeningDone);
  }

  void _monitorStatus(Function() onDone) {
    Future.doWhile(() async {
      await Future.delayed(const Duration(milliseconds: 500));
      if (!_speech.isListening) {
        onDone();
        return false;
      }
      return _speech.isListening;
    });
  }

  Future<void> stopListening() async {
    if (_speech.isListening) {
      await _speech.stop();
    }
  }

  bool get isListening => _speech.isListening;
}

// ==========================================
// CONTRÔLEUR DE TEXTE ENRICHI POUR L'ÉDITEUR
// ==========================================
class PrompterTextController extends TextEditingController {
  Color _defaultColor;

  PrompterTextController({String? text, required Color defaultColor})
      : _defaultColor = defaultColor,
        super(text: text);

  Color get defaultColor => _defaultColor;

  set defaultColor(Color color) {
    if (_defaultColor != color) {
      _defaultColor = color;
      notifyListeners();
    }
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final List<InlineSpan> spans = [];
    final RegExp regExp = RegExp(
      r'\[(white|yellow|green|cyan|red)\](.*?)\[/\1\]',
      caseSensitive: false,
      dotAll: true,
    );

    int lastMatchEnd = 0;
    for (final Match match in regExp.allMatches(text)) {
      if (match.start > lastMatchEnd) {
        spans.add(TextSpan(
          text: text.substring(lastMatchEnd, match.start),
          style: style?.copyWith(color: defaultColor),
        ));
      }
      
      final colorStr = match.group(1)!.toLowerCase();
      Color spanColor = defaultColor;
      switch (colorStr) {
        case 'white': spanColor = Colors.white; break;
        case 'yellow': spanColor = Colors.yellow; break;
        case 'green': spanColor = Colors.greenAccent; break;
        case 'cyan': spanColor = Colors.cyanAccent; break;
        case 'red': spanColor = Colors.redAccent; break;
      }

      final tagStartLength = match.group(1)!.length + 2; 
      final tagEndLength = match.group(1)!.length + 3; 
      
      final startTag = match.group(0)!.substring(0, tagStartLength);
      final innerText = match.group(2)!;
      final endTag = match.group(0)!.substring(match.group(0)!.length - tagEndLength);

      final hiddenStyle = style?.copyWith(
        color: Colors.transparent,
        fontSize: 2.0, 
      );

      spans.add(TextSpan(text: startTag, style: hiddenStyle));
      spans.add(TextSpan(
        text: innerText,
        style: style?.copyWith(color: spanColor, fontWeight: FontWeight.bold),
      ));
      spans.add(TextSpan(text: endTag, style: hiddenStyle));
      
      lastMatchEnd = match.end;
    }

    if (lastMatchEnd < text.length) {
      spans.add(TextSpan(
        text: text.substring(lastMatchEnd),
        style: style?.copyWith(color: defaultColor),
      ));
    }

    return TextSpan(style: style, children: spans);
  }
}

// ==========================================
// 0. ÉCRAN DE BIBLIOTHÈQUE DE SCRIPTS
// ==========================================
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  List<String> _savedScripts = [];
  Map<String, String> _scriptContents = {};

  @override
  void initState() {
    super.initState();
    _loadScripts();
  }

  Future<void> _loadScripts() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys();
    List<String> loadedTitles = [];
    Map<String, String> loadedContents = {};

    for (String key in keys) {
      if (key.startsWith('script_')) {
        String title = key.replaceFirst('script_', '');
        String? content = prefs.getString(key);
        if (content != null) {
          loadedTitles.add(title);
          loadedContents[title] = content;
        }
      }
    }

    if (loadedTitles.isEmpty) {
      loadedTitles.add('Mon premier script');
      loadedContents['Mon premier script'] = 'Bonjour et bienvenue dans votre prompteur pro.\n\nVous pouvez modifier ce texte, l\'importer, ou en créer de nouveaux.\n\nBon tournage !';
      await prefs.setString('script_Mon premier script', loadedContents['Mon premier script']!);
    }

    setState(() {
      _savedScripts = loadedTitles;
      _scriptContents = loadedContents;
    });
  }

  Future<void> _deleteScript(String title) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('script_$title');
    _loadScripts();
  }

  void _openEditor({String? title, String? content}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditorScreen(
          initialTitle: title ?? 'Nouveau script',
          initialContent: content ?? '',
          onSave: _loadScripts,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🎬 Mes Scripts (Prompteur Pro)'),
        backgroundColor: Colors.grey[900],
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle, color: Colors.red, size: 28),
            onPressed: () => _openEditor(),
            tooltip: 'Créer un script',
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: ListView.builder(
        itemCount: _savedScripts.length,
        itemBuilder: (context, index) {
          final title = _savedScripts[index];
          final content = _scriptContents[title] ?? '';
          return Card(
            color: Colors.grey[900],
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ListTile(
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              subtitle: Text(
                content,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.grey),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: Colors.redAccent),
                onPressed: () => _deleteScript(title),
              ),
              onTap: () => _openEditor(title: title, content: content),
            ),
          );
        },
      ),
    );
  }
}

// ==========================================
// 1. ÉCRAN D'ÉDITION & PARAMÉTRAGE
// ==========================================
class EditorScreen extends StatefulWidget {
  final String initialTitle;
  final String initialContent;
  final VoidCallback onSave;

  const EditorScreen({
    super.key,
    required this.initialTitle,
    required this.initialContent,
    required this.onSave,
  });

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late TextEditingController _titleController;
  late PrompterTextController _textController;
  final FocusNode _editorFocusNode = FocusNode();

  Color _textColor = Colors.yellow;
  Color _bgColor = Colors.black;
  double _scrollSpeed = 3.0;
  double _fontSize = 60.0;
  double _sidePadding = 150.0;
  bool _isMirrored = false;
  bool _enableCountdown = true;

  bool _showTextPalette = false;
  bool _showBgPalette = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialTitle);
    _textController = PrompterTextController(
      text: widget.initialContent,
      defaultColor: _textColor,
    );
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _editorFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _textController.dispose();
    _editorFocusNode.dispose();
    super.dispose();
  }

  Future<void> _saveScript() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    if (widget.initialTitle != title && widget.initialTitle.isNotEmpty) {
      await prefs.remove('script_${widget.initialTitle}');
    }
    await prefs.setString('script_$title', _textController.text);
    widget.onSave();
  }

  Future<void> _importFile() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['txt'],
      );

      if (result != null && result.files.single.path != null) {
        final filePath = result.files.single.path!;
        final file = File(filePath);
        final content = await file.readAsString();

        setState(() {
          _textController.text = content;
        });
        _saveScript();
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur lors de l\'importation : $e')),
      );
    }
  }

  void _applyTextColor(Color color) {
    setState(() {
      _showTextPalette = false;
    });

    final selection = _textController.selection;
    final text = _textController.text;

    if (selection.isValid && !selection.isCollapsed) {
      final start = selection.start;
      final end = selection.end;
      
      String selectedText = text.substring(start, end);
      selectedText = selectedText.replaceAll(RegExp(r'\[\/?(white|yellow|green|cyan|red)\]', caseSensitive: false), '');
      
      final colorName = _colorToString(color);
      final taggedText = '[$colorName]$selectedText[/$colorName]';

      final newText = text.replaceRange(start, end, taggedText);
      
      _textController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: start + taggedText.length),
      );
      
      _editorFocusNode.requestFocus();
    } else {
      setState(() {
        _textColor = color;
      });
      _textController.defaultColor = color; 
    }
    _saveScript();
  }

  String _colorToString(Color color) {
    if (color == Colors.white) return 'white';
    if (color == Colors.yellow) return 'yellow';
    if (color == Colors.greenAccent) return 'green';
    if (color == Colors.cyanAccent) return 'cyan';
    if (color == Colors.redAccent) return 'red';
    return 'yellow';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        title: TextField(
          controller: _titleController,
          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          decoration: const InputDecoration(border: InputBorder.none),
          onChanged: (_) => _saveScript(),
        ),
        backgroundColor: Colors.grey[900],
        actions: [
          IconButton(
            icon: const Icon(Icons.file_upload),
            onPressed: _importFile,
            tooltip: 'Importer un fichier (.txt)',
          ),
          IconButton(
            icon: const Icon(Icons.clear),
            onPressed: () {
              setState(() => _textController.clear());
              _saveScript();
            },
            tooltip: 'Effacer le texte',
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            icon: const Icon(Icons.play_arrow),
            label: const Text('LANCER'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _saveScript();
              if (_textController.text.isNotEmpty) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => PrompterScreen(
                      text: _textController.text,
                      textColor: _textColor,
                      bgColor: _bgColor,
                      initialSpeed: _scrollSpeed,
                      initialFontSize: _fontSize,
                      initialPadding: _sidePadding,
                      initialMirrored: _isMirrored,
                      enableCountdown: _enableCountdown,
                    ),
                  ),
                );
              }
            },
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Focus(
              canRequestFocus: false,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: Colors.grey[900]?.withOpacity(0.95),
                child: Row(
                  children: [
                    const Text('Texte :', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () => setState(() {
                        _showTextPalette = !_showTextPalette;
                        _showBgPalette = false;
                      }),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: _textColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white54, width: 1.5),
                        ),
                      ),
                    ),
                    if (_showTextPalette) ...[
                      const SizedBox(width: 8),
                      ...[Colors.white, Colors.yellow, Colors.greenAccent, Colors.cyanAccent, Colors.redAccent]
                          .map((c) => Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 3),
                                child: GestureDetector(
                                  onTap: () => _applyTextColor(c),
                                  child: Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                                  ),
                                ),
                              )),
                    ],

                    const Spacer(),

                    const Text('Fond :', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () => setState(() {
                        _showBgPalette = !_showBgPalette;
                        _showTextPalette = false;
                      }),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: _bgColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white54, width: 1.5),
                        ),
                      ),
                    ),
                    if (_showBgPalette) ...[
                      const SizedBox(width: 8),
                      ...[Colors.black, Colors.grey[900]!, Colors.blueGrey[900]!, Colors.white]
                          .map((c) => Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 3),
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _bgColor = c;
                                    _showBgPalette = false;
                                  }),
                                  child: Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: c,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.grey),
                                    ),
                                  ),
                                ),
                              )),
                    ],

                    const Spacer(),
                    
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _textController,
                      builder: (context, value, child) {
                        final text = value.text;
                        final cleanText = text.replaceAll(RegExp(r'\[\/?(white|yellow|green|cyan|red)\]', caseSensitive: false), '');
                        
                        final words = cleanText.trim().split(RegExp(r'\s+'));
                        final wordCount = cleanText.trim().isEmpty ? 0 : words.where((w) => w.isNotEmpty).length;
                        
                        final totalSeconds = (wordCount / 130 * 60).round();
                        final m = totalSeconds ~/ 60;
                        final s = totalSeconds % 60;
                        final timeStr = m > 0 ? "${m}m ${s}s" : "${s}s";

                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.access_time, size: 14, color: Colors.grey),
                            const SizedBox(width: 4),
                            Text(timeStr, style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.bold)),
                          ],
                        );
                      },
                    ),

                    const SizedBox(width: 16),
                    
                    IconButton(
                      icon: Icon(
                        _enableCountdown ? Icons.timer : Icons.timer_off, 
                        size: 20, 
                        color: _enableCountdown ? Colors.orange : Colors.white
                      ),
                      onPressed: () => setState(() => _enableCountdown = !_enableCountdown),
                      tooltip: _enableCountdown ? 'Désactiver le décompte' : 'Activer le décompte',
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.zero,
                    ),

                    const SizedBox(width: 16),

                    IconButton(
                      icon: Icon(Icons.flip, size: 20, color: _isMirrored ? Colors.blue : Colors.white),
                      onPressed: () => setState(() => _isMirrored = !_isMirrored),
                      tooltip: 'Mode miroir',
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
            ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: TextField(
                  controller: _textController,
                  focusNode: _editorFocusNode,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  keyboardType: TextInputType.multiline,
                  enableInteractiveSelection: true,
                  style: const TextStyle(fontSize: 20),
                  decoration: InputDecoration(
                    hintText: 'Collez, tapez ou importez votre texte ici...',
                    hintStyle: TextStyle(color: _textColor.withOpacity(0.4)),
                    border: InputBorder.none,
                  ),
                  onChanged: (_) => _saveScript(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// 2. ÉCRAN PROMPTEUR (Moteur Pro, Voice Sync & Anticipation Équilibrée)
// ==========================================
class PrompterScreen extends StatefulWidget {
  final String text;
  final Color textColor;
  final Color bgColor;
  final double initialSpeed;
  final double initialFontSize;
  final double initialPadding;
  final bool initialMirrored;
  final bool enableCountdown;

  const PrompterScreen({
    super.key,
    required this.text,
    required this.textColor,
    required this.bgColor,
    required this.initialSpeed,
    required this.initialFontSize,
    required this.initialPadding,
    required this.initialMirrored,
    required this.enableCountdown,
  });

  @override
  State<PrompterScreen> createState() => _PrompterScreenState();
}

class _PrompterScreenState extends State<PrompterScreen> {
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  Timer? _timer;

  bool _isCountingDown = true;
  int _countdownValue = 3;
  bool _isPlaying = false; 
  
  late bool _isMirrored;
  late double _scrollSpeed;
  late double _fontSize;
  late double _sidePadding;
  late Color _textColor;
  late Color _bgColor;

  bool _controlsOnLeft = false;
  double _progress = 0.0;

  // --- VARIABLES SUIVI VOCAL & SURBRILLANCE ---
  final SpeechService _speechService = SpeechService();
  bool _isVoiceSyncEnabled = false;
  bool _isListening = false;
  String _cleanScript = "";
  String _stemmedScript = ""; 
  int _lastFoundIndex = 0;
  int _matchLength = 0;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _focusNode.requestFocus();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _scrollSpeed = widget.initialSpeed;
    _fontSize = widget.initialFontSize;
    _sidePadding = widget.initialPadding;
    _isMirrored = widget.initialMirrored;
    _textColor = widget.textColor;
    _bgColor = widget.bgColor;

    String rawClean = widget.text
        .replaceAll(RegExp(r'\[\/?(white|yellow|green|cyan|red)\]', caseSensitive: false), '')
        .replaceAll('\n', ' ');
    
    _cleanScript = _normalizeText(rawClean);
    _stemmedScript = _stemText(rawClean);

    _scrollController.addListener(_updateProgress);
    
    if (widget.enableCountdown) {
      _startCountdown();
    } else {
      _isCountingDown = false;
    }
  }

  void _startCountdown() {
    setState(() {
      _isCountingDown = true;
      _countdownValue = 3;
    });

    Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _countdownValue--;
        if (_countdownValue == 0) {
          timer.cancel();
          _isCountingDown = false;
          _togglePlayPause();
        }
      });
    });
  }

  void _updateProgress() {
    if (_scrollController.hasClients) {
      final max = _scrollController.position.maxScrollExtent;
      final current = _scrollController.position.pixels;
      if (max > 0) {
        setState(() {
          _progress = (current / max).clamp(0.0, 1.0);
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _speechService.stopListening();
    _scrollController.dispose();
    _focusNode.dispose();
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  // --- FONCTIONS UTILITAIRES DE NORMALISATION & STEMMING ---
  String _normalizeText(String input) {
    String result = input.toLowerCase();
    const accents = {
      'à': 'a', 'â': 'a', 'ä': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'î': 'i', 'ï': 'i',
      'ô': 'o', 'ö': 'o',
      'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c'
    };
    accents.forEach((key, value) {
      result = result.replaceAll(key, value);
    });
    result = result.replaceAll(RegExp(r'[^\w\s]', unicode: true), ' ');
    return result;
  }

  String _stemText(String input) {
    String normalized = _normalizeText(input);
    List<String> words = normalized.split(RegExp(r'\s+'));
    List<String> stemmedWords = words.map((w) {
      if (w.length > 3 && (w.endsWith('s') || w.endsWith('x') || w.endsWith('z'))) {
        return w.substring(0, w.length - 1);
      }
      return w;
    }).toList();
    return stemmedWords.join(' ');
  }

  // --- LOGIQUE SUIVI VOCAL AVEC ANTICIPATION ÉQUILIBRÉE ---
  void _toggleVoiceSync() async {
    if (_isVoiceSyncEnabled) {
      await _speechService.stopListening();
      setState(() {
        _isVoiceSyncEnabled = false;
        _isListening = false;
        _matchLength = 0;
      });
      return;
    }

    if (_isPlaying) _togglePlayPause(); 

    setState(() {
      _isVoiceSyncEnabled = true;
      _isListening = true;
    });

    await _speechService.startListening(
      onResultText: (recognizedText) {
        if (!_isVoiceSyncEnabled || !mounted) return;

        String spoken = _stemText(recognizedText);
        List<String> words = spoken.trim().split(RegExp(r'\s+'));

        if (words.isNotEmpty) {
          int wordCount = words.length;
          String targetPhrase = "";
          if (wordCount >= 3) {
            targetPhrase = "${words[wordCount - 3]} ${words[wordCount - 2]} ${words[wordCount - 1]}";
          } else if (wordCount == 2) {
            targetPhrase = "${words[0]} ${words[1]}";
          } else {
            targetPhrase = words[0];
          }

          int index = _stemmedScript.indexOf(targetPhrase);
          
          if (index != -1) {
            setState(() {
              _lastFoundIndex = index;
              _matchLength = targetPhrase.length;
            });
            
            double progressRatio = index / _stemmedScript.length;
            
            if (_scrollController.hasClients) {
              double targetPixels = progressRatio * _scrollController.position.maxScrollExtent;
              
              // ANTICIPATION ÉQUILIBRÉE : Décalage de 200 pixels pour voir la suite confortablement
              targetPixels = (targetPixels + 200).clamp(0.0, _scrollController.position.maxScrollExtent);
              
              _scrollController.animateTo(
                targetPixels,
                duration: const Duration(milliseconds: 450), 
                curve: Curves.easeOut,
              );
            }
          }
        }
      },
      onListeningDone: () {
        if (mounted) {
          setState(() {
            _isVoiceSyncEnabled = false;
            _isListening = false;
            _matchLength = 0;
          });
        }
      },
    );
  }

  void _togglePlayPause() {
    if (_isCountingDown) return;
    
    if (!_isPlaying && _isVoiceSyncEnabled) {
      _toggleVoiceSync(); 
    }

    setState(() {
      _isPlaying = !_isPlaying;
    });

    if (_isPlaying) {
      _timer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
        if (_scrollController.hasClients) {
          final double maxScroll = _scrollController.position.maxScrollExtent;
          final double currentScroll = _scrollController.position.pixels;

          if (currentScroll < maxScroll) {
            _scrollController.jumpTo(currentScroll + (_scrollSpeed / 2));
          } else {
            _togglePlayPause();
          }
        }
      });
    } else {
      _timer?.cancel();
    }
  }

  void _jumpToTop() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
      _lastFoundIndex = 0;
      _matchLength = 0;
    }
    if (_isPlaying) {
      _togglePlayPause();
    }
  }

  // --- PARSEUR DE TEXTE AVEC SURBRILLANCE VISUELLE ---
  List<InlineSpan> _parseColoredText(String text, int highlightStart, int highlightLength) {
    final List<InlineSpan> spans = [];
    final RegExp regExp = RegExp(
      r'\[(white|yellow|green|cyan|red)\](.*?)\[/\1\]',
      caseSensitive: false,
      dotAll: true,
    );

    int lastMatchEnd = 0;
    int cleanIndex = 0;

    void addTextWithHighlight(String chunk, Color baseColor) {
      if (chunk.isEmpty) return;
      
      int chunkStartClean = cleanIndex;
      int chunkEndClean = cleanIndex + chunk.length;
      cleanIndex = chunkEndClean;

      int hlStart = highlightStart;
      int hlEnd = highlightStart + highlightLength;

      if (highlightLength <= 0 || hlEnd <= chunkStartClean || hlStart >= chunkEndClean) {
        spans.add(TextSpan(
          text: chunk,
          style: TextStyle(color: baseColor, fontWeight: FontWeight.bold),
        ));
      } else {
        int overlapStart = hlStart > chunkStartClean ? hlStart : chunkStartClean;
        int overlapEnd = hlEnd < chunkEndClean ? hlEnd : chunkEndClean;

        int localStart = overlapStart - chunkStartClean;
        int localEnd = overlapEnd - chunkStartClean;

        if (localStart > 0) {
          spans.add(TextSpan(
            text: chunk.substring(0, localStart),
            style: TextStyle(color: baseColor, fontWeight: FontWeight.bold),
          ));
        }

        spans.add(TextSpan(
          text: chunk.substring(localStart, localEnd),
          style: TextStyle(
            color: Colors.cyanAccent,
            backgroundColor: Colors.blue.withOpacity(0.5),
            fontWeight: FontWeight.bold,
          ),
        ));

        if (localEnd < chunk.length) {
          spans.add(TextSpan(
            text: chunk.substring(localEnd),
            style: TextStyle(color: baseColor, fontWeight: FontWeight.bold),
          ));
        }
      }
    }

    for (final Match match in regExp.allMatches(text)) {
      if (match.start > lastMatchEnd) {
        addTextWithHighlight(text.substring(lastMatchEnd, match.start), _textColor);
      }
      
      final colorStr = match.group(1)!.toLowerCase();
      final content = match.group(2)!;
      Color spanColor = _textColor;
      switch (colorStr) {
        case 'white': spanColor = Colors.white; break;
        case 'yellow': spanColor = Colors.yellow; break;
        case 'green': spanColor = Colors.greenAccent; break;
        case 'cyan': spanColor = Colors.cyanAccent; break;
        case 'red': spanColor = Colors.redAccent; break;
      }
      
      addTextWithHighlight(content, spanColor);
      lastMatchEnd = match.end;
    }

    if (lastMatchEnd < text.length) {
      addTextWithHighlight(text.substring(lastMatchEnd), _textColor);
    }

    return spans;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.space || 
          event.logicalKey == LogicalKeyboardKey.mediaPlayPause) {
        _togglePlayPause();
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        setState(() => _scrollSpeed = (_scrollSpeed + 0.5).clamp(0.5, 10.0));
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        setState(() => _scrollSpeed = (_scrollSpeed - 0.5).clamp(0.5, 10.0));
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      body: Focus(
        focusNode: _focusNode,
        onKeyEvent: _handleKeyEvent,
        child: Stack(
          children: [
            NotificationListener<ScrollStartNotification>(
              onNotification: (notification) {
                if (_isPlaying && notification.dragDetails != null) {
                  setState(() {
                    _isPlaying = false;
                    _timer?.cancel();
                  });
                }
                return false;
              },
              child: GestureDetector(
                onTap: _togglePlayPause,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: _sidePadding),
                    child: Transform.scale(
                      scaleX: _isMirrored ? -1 : 1,
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: MediaQuery.of(context).size.height / 2,
                          ),
                          child: RichText(
                            textAlign: TextAlign.center,
                            text: TextSpan(
                              children: _parseColoredText(widget.text, _lastFoundIndex, _matchLength),
                              style: TextStyle(
                                fontSize: _fontSize,
                                height: 1.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            Align(
              alignment: Alignment.center,
              child: Container(
                height: 2,
                color: Colors.red.withOpacity(0.5),
                margin: EdgeInsets.symmetric(horizontal: _sidePadding),
              ),
            ),

            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                value: _progress,
                backgroundColor: Colors.white12,
                valueColor: AlwaysStoppedAnimation<Color>(_isVoiceSyncEnabled ? Colors.blue : Colors.red),
                minHeight: 3,
              ),
            ),

            if (_isCountingDown)
              Container(
                color: Colors.black.withOpacity(0.85),
                child: Center(
                  child: Text(
                    _countdownValue > 0 ? '$_countdownValue' : 'ACTION !',
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 100,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),

            if ((_isPlaying || _isVoiceSyncEnabled) && !_isCountingDown)
              Positioned(
                right: _controlsOnLeft ? null : 12,
                left: _controlsOnLeft ? 12 : null,
                top: 20,
                bottom: 20,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    decoration: BoxDecoration(
                      color: Colors.grey[900]?.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.vertical_align_top, color: Colors.white, size: 22),
                          onPressed: _jumpToTop,
                          tooltip: 'Revenir tout en haut',
                        ),
                        const SizedBox(height: 12),
                        
                        if (_isVoiceSyncEnabled)
                           IconButton(
                            icon: const Icon(Icons.mic, color: Colors.blue, size: 22),
                            onPressed: _toggleVoiceSync,
                            tooltip: 'Arrêter le suivi vocal',
                          )
                        else
                          IconButton(
                            icon: const Icon(Icons.pause, color: Colors.orange, size: 22),
                            onPressed: _togglePlayPause,
                            tooltip: 'Pause',
                          ),
                      ],
                    ),
                  ),
                ),
              ),

            if (!_isPlaying && !_isVoiceSyncEnabled && !_isCountingDown)
              Positioned(
                bottom: 20,
                left: 20,
                right: 20,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey[900]?.withOpacity(0.95),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back),
                        onPressed: () => Navigator.pop(context),
                        tooltip: 'Retour',
                      ),
                      IconButton(
                        icon: Icon(_isMirrored ? Icons.flip : Icons.flip_camera_android),
                        color: _isMirrored ? Colors.blue : Colors.white,
                        onPressed: () => setState(() => _isMirrored = !_isMirrored),
                        tooltip: 'Mode miroir',
                      ),
                      
                      IconButton(
                        icon: Transform.scale(
                          scaleX: _controlsOnLeft ? 1 : -1,
                          child: const Icon(Icons.view_sidebar),
                        ),
                        color: Colors.white,
                        onPressed: () => setState(() => _controlsOnLeft = !_controlsOnLeft),
                        tooltip: 'Changer les contrôles de côté',
                      ),
                      
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.speed, size: 16, color: Colors.green),
                            Slider(
                              value: _scrollSpeed,
                              min: 0.5,
                              max: 10.0,
                              activeColor: Colors.green,
                              onChanged: (v) => setState(() => _scrollSpeed = v),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.format_size, size: 16, color: Colors.orange),
                            Slider(
                              value: _fontSize,
                              min: 20.0,
                              max: 120.0,
                              activeColor: Colors.orange,
                              onChanged: (v) => setState(() => _fontSize = v),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.aspect_ratio, size: 16, color: Colors.purple),
                            Slider(
                              value: _sidePadding,
                              min: 20.0,
                              max: 300.0,
                              activeColor: Colors.purple,
                              onChanged: (v) => setState(() => _sidePadding = v),
                            ),
                          ],
                        ),
                      ),
                      
                      FloatingActionButton(
                        heroTag: 'voiceBtn',
                        backgroundColor: Colors.blue,
                        onPressed: _toggleVoiceSync,
                        tooltip: 'Activer le suivi vocal',
                        child: const Icon(Icons.mic, color: Colors.white),
                      ),
                      const SizedBox(width: 8),

                      FloatingActionButton(
                        heroTag: 'playBtn',
                        backgroundColor: Colors.red,
                        onPressed: _togglePlayPause,
                        tooltip: 'Lecture classique',
                        child: const Icon(Icons.play_arrow, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}