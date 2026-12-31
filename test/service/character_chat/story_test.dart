import 'dart:convert';

import 'package:anx_reader/service/character_chat/story.dart';
import 'package:anx_reader/service/character_chat/story_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';

const old = CharacterView(
  person: 'A',
  name: 'Rosa',
  moment: 'Retired',
  period: 2,
  state: 'I know the signature was forged.',
);
const young = CharacterView(
  person: 'A',
  name: 'Rosie',
  moment: 'Waiting at the station',
  period: 1,
  state: 'I trust this letter.',
);
const father = CharacterView(
  person: 'B',
  name: 'Father',
  moment: 'On the platform',
  period: 1,
  state: 'I bought a one-way ticket yesterday.',
);
const late = (section: 0, offset: 9);
const early = (section: 1, offset: 12);

const outline = {
  'cast': {'A': 'Rosa, Rosie', 'B': 'Father'},
  'setting': 'Station',
  'narration': 'Rosa remembering',
  'timeline': ['Childhood', 'Retirement'],
};

Map<String, dynamic> scene(int line, String quote, List<CharacterView> views,
        {bool through = false}) =>
    {
      'line': line,
      if (through) 'through': quote else 'from': quote,
      'event': 'A secret is revealed',
      'pov': 'An adult remembering childhood',
      'views': views.map((v) => v.toJson()).toList(),
    };

Future<StoryIndex> analyze(
  List<String> sections,
  List<Object> replies, {
  Map<String, dynamic>? checkpoint,
  bool Function()? cancelled,
  void Function(int)? progress,
}) {
  return StoryAnalyzer(sections).analyze(
    request: (_, data) async {
      final reply = replies.removeAt(0);
      return reply is String ? reply : jsonEncode(reply);
    },
    checkpoint: checkpoint ?? {},
    saveCheckpoint: (n, result) async => checkpoint?[n.toString()] = result,
    cancelled: cancelled ?? () => false,
    progress: progress ?? (_) {},
  );
}

void main() {
  test(
      'story time, identity and session control memory, not page or visit order',
      () {
    final session = StorySession([
      const Encounter(late, old, 'Do you know me?', 'We never met.'),
      const Encounter(early, father, 'Our secret', 'Keep it.'),
      const Encounter(early, young, 'Remember the blue boat.', 'I promise.'),
    ]);
    final older = session.prompt(late, old);
    expect(older, contains('blue boat'));
    expect(older, contains('Do you know me?'));
    expect(
        older.indexOf('blue boat'), lessThan(older.indexOf('Do you know me?')));
    expect(older, isNot(contains('Our secret')));
    expect(older, isNot(contains('We never met.')));
    expect(session.turns.first.answer, 'We never met.');
    expect(session.prompt(early, young), isNot(contains('Do you know me?')));
    expect(session.prompt(early, father), isNot(contains('blue boat')));
    expect(StorySession([]).prompt(late, old), isNot(contains('blue boat')));
    expect(session.prompt((section: 1, offset: 11), young),
        isNot(contains('blue boat')));
    expect(session.prompt(early, young), contains('blue boat'));
  });

  test('same sentence allows separate narrator and witness without hindsight',
      () async {
    const text = 'I remember the day.';
    final index = await analyze([
      text
    ], [
      outline,
      {
        'scenes': [
          scene(0, 'I remember', [young, old, father])
        ]
      },
    ]);
    final views = index.at(late)!.views;
    final prompt = StorySession([]).prompt(late, views.first);
    expect(views, hasLength(3));
    expect(prompt, contains('I trust this letter'));
    for (final hidden in [
      'forged',
      'one-way',
      'secret',
      'narrator and witness',
      text
    ]) {
      expect(prompt, isNot(contains(hidden)));
    }
    expect(StorySession([]).prompt(late, views.last), contains('one-way'));
  });

  test('exact end of a repeated quote changes knowledge within a clause',
      () async {
    const text = 'Wait. Wait. I saw the seal break.';
    const informed = CharacterView(
        person: 'A',
        name: 'Rosie',
        moment: 'After opening',
        period: 1,
        state: 'I see the truth.');
    final index = await analyze([
      text
    ], [
      outline,
      {
        'scenes': [
          scene(0, 'Wait', [young]),
          scene(1, 'Wait', [father]),
          scene(2, 'seal break', [informed], through: true),
        ]
      },
    ]);
    CharacterView? at(int end) =>
        index.at((section: 0, offset: end))?.views.single;
    expect(at(5)?.name, 'Rosie');
    expect(at(10)?.name, 'Father');
    expect(at(text.indexOf('break'))?.name, 'Father');
    expect(at(text.indexOf('break') + 5)?.state, 'I see the truth.');
    expect(index.at((section: 1, offset: 1)), isNull);
  });

  test('only witnessed words up to the selected letter enter the prompt',
      () async {
    const text = '🚂 I waited. He had lied. I read: one-way ticket.';
    final index = await analyze([
      text
    ], [
      outline,
      {
        'scenes': [
          {
            ...scene(0, '🚂', []),
            'views': [
              {
                ...young.toJson(),
                'period': 'T1',
                'observed': [0, 2]
              },
              {
                ...father.toJson(),
                'observed': [1]
              },
            ],
          },
        ]
      },
    ]);
    final saved = StoryIndex.fromJson(jsonDecode(jsonEncode(index)));
    final child = saved.scenes.single.views.first;
    String at(int offset) => StorySession([])
        .prompt((section: 0, offset: offset), child, prefix: text);
    final before = at(text.indexOf('one-way'));
    expect(before, contains('🚂 I waited.'));
    expect(before, isNot(contains('one-way')));
    expect(at(text.indexOf('ticket')), contains('one-way'));
    expect(at(text.indexOf('ticket')), isNot(contains('ticket')));
    expect(at(text.length), isNot(contains('He had lied')));
    expect(at(text.length), contains('one-way ticket'));
  });

  test('unplaced views do not export memory to any other point', () {
    const unknown = CharacterView(
        person: 'A',
        name: 'Rosie',
        moment: 'A dream',
        period: null,
        state: 'I am drifting');
    final session =
        StorySession([const Encounter(early, unknown, 'dream only', 'Yes')]);
    expect(session.prompt(early, unknown), contains('dream only'));
    expect(session.prompt(late, unknown), isNot(contains('dream only')));
    expect(session.prompt(early, young), isNot(contains('dream only')));
    expect(session.prompt(late, old), isNot(contains('dream only')));
  });

  test('completed scenes carry only the speaker’s own earlier experiences', () {
    CharacterView withMemory(CharacterView view, String memory) =>
        CharacterView.fromJson({...view.toJson(), 'recollection': memory});
    final book = StoryIndex(outline, [
      StoryScene(
          (section: 0, offset: 1),
          'Station',
          'Elder',
          [
            withMemory(old, 'My daughter came with me.'),
          ]),
      StoryScene(
          (section: 1, offset: 1),
          'Flashback',
          'Child',
          [
            withMemory(young, 'I trusted the promise.'),
            withMemory(father, 'I hid the ticket.'),
          ]),
      StoryScene(
          (section: 2, offset: 1),
          'Return',
          'Elder',
          [
            withMemory(old, 'I discovered the lie.'),
          ]),
    ]);
    final session = StorySession([]);
    expect(book.pastFor(early, young), isEmpty);
    final retired = session.prompt(late, old, book: book);
    expect(retired, contains('trusted the promise'));
    expect(retired, isNot(contains('My daughter')));
    expect(retired, isNot(contains('hid the ticket')));
    expect(retired, isNot(contains('discovered the lie')));
    expect(book.pastFor((section: 2, offset: 2), old),
        ['I trusted the promise.', 'My daughter came with me.']);
  });

  test('private facts require the right holder, period and scene', () async {
    final book = await analyze([
      'Station.'
    ], [
      {
        ...outline,
        'private': [
          {
            'person': 'B',
            'period': 1,
            'fact': 'The key is hidden.',
            'learners': ['A']
          },
          {'person': 'A', 'period': 2, 'fact': 'I kept a letter.'},
          {'person': 'A', 'period': 1, 'fact': 'No scene grants this.'},
        ]
      },
      {
        'scenes': [
          {
            ...scene(0, 'Station', []),
            'views': [
              for (final v in [young, old, father])
                {
                  ...v.toJson(),
                  'knows': [1, 2]
                },
            ]
          },
        ]
      },
    ]);
    final views = book.scenes.single.views;
    expect(views.first.state, young.state);
    expect(views[1].state, contains('I kept a letter.'));
    expect(views[1].state, isNot(contains('key')));
    expect(views[1].state, isNot(contains('No scene')));
    expect(views.last.state, contains('The key is hidden.'));
  });

  test('a new observation is separated from a now outdated reply', () async {
    const text = 'A sealed letter. I see a ticket.';
    final book = await analyze([
      text
    ], [
      outline,
      {
        'scenes': [
          {
            ...scene(0, 'A sealed', []),
            'views': [
              {
                ...young.toJson(),
                'observed': [0, 1]
              },
            ]
          },
        ]
      },
    ]);
    final view = book.scenes.single.views.first;
    final session = StorySession([
      Encounter((section: 0, offset: text.indexOf(' I')), view,
          'What is inside?', 'I cannot tell.'),
    ]);
    final role =
        session.prompt((section: 0, offset: text.length), view, prefix: text);
    expect(role, contains('I cannot tell.'));
    expect(role.indexOf('New evidence'),
        greaterThan(role.indexOf('I cannot tell.')));
    expect(role.indexOf('ticket'), greaterThan(role.indexOf('New evidence')));
    final repeated = session.prompt((section: 0, offset: text.length), view,
        prefix: text, question: 'What is inside?');
    expect(repeated, contains('What is inside?'));
    expect(repeated, isNot(contains('I cannot tell.')));
    expect(session.turns.single.answer, 'I cannot tell.');
  });

  test('a long conversation keeps the first meeting and recent details', () {
    final session = StorySession([
      Encounter(early, young, 'Our password is cobalt', 'long reply' * 3000),
      for (var i = 0; i < 500; i++)
        Encounter(late, old, 'Conversation about the weather $i', 'Yes'),
    ]);
    final prompt = session.prompt(late, old);
    expect(prompt, contains('Our password is cobalt'));
    expect(prompt, contains('weather 499'));
    expect(prompt, isNot(contains('long reply')));
    expect(prompt.length, lessThan(15000));
    expect(session.turns, hasLength(501));
  });

  test('ambiguous evidence is rejected and only valid steps resume', () async {
    final checkpoint = <String, dynamic>{};
    const source = ['echo echo'];
    await expectLater(
        analyze(
            source,
            [
              outline,
              {
                'scenes': [
                  scene(0, 'echo', [young])
                ]
              },
            ],
            checkpoint: checkpoint),
        throwsFormatException);
    expect(checkpoint.keys, ['0']);
    final resumed = await analyze(
        source,
        [
          {
            'scenes': [
              scene(0, 'echo echo', [young])
            ]
          },
        ],
        checkpoint: checkpoint);
    expect(resumed.scenes.single.views.single.name, 'Rosie');
    expect(checkpoint.keys, ['0', '1']);
  });

  test(
      'preparation can stop between requests and never publishes a partial index',
      () async {
    var stopped = false;
    final replies = <Object>[outline, 'should not be requested'];
    await expectLater(
        analyze(['Wait.'], replies,
            cancelled: () => stopped, progress: (_) => stopped = true),
        throwsStateError);
    expect(replies, ['should not be requested']);
  });

  test('later evidence reaches earlier scenes in a multi-part work', () async {
    final analyzer = StoryAnalyzer(['First. ' * 180, 'Last.']);
    final calls = <dynamic>[];
    final index = await analyzer.analyze(
      request: (system, data) async {
        calls.add(jsonDecode(data));
        return jsonEncode(switch (calls.length) {
          1 || 2 => outline,
          3 => {...outline, 'setting': 'Reconciled from both parts'},
          4 => {
              'scenes': [
                scene(0, 'First', [young])
              ]
            },
          _ => {
              'scenes': [
                scene(0, 'Last', [old])
              ]
            },
        });
      },
      checkpoint: {},
      saveCheckpoint: (_, __) async {},
      cancelled: () => false,
      progress: (_) {},
    );
    expect(calls, hasLength(5));
    expect(analyzer.requests, calls.length);
    expect(calls[3]['book']['setting'], 'Reconciled from both parts');
    expect(index.scenes.map((s) => s.start.section), [0, 1]);
  });
}
