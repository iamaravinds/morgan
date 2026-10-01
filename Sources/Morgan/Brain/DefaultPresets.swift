import Foundation

/// Embedded default message presets. Export from Settings → Presets to customise.
/// Templates: {user} {pet} {time} {date} {fact} {text} {n}
enum DefaultPresets {
    static let json = """
{
  "version": 1,
  "categories": {
    "screen_here": [
      "Looks like you're in {ctx}.",
      "I see {ctx} on screen.",
      "Sitting on {ctx} right now."
    ],
    "screen_perm": [
      "To read the screen I need Screen Recording permission. Grant it in System Settings, then I can actually see this."
    ],
    "repo_added": [
      "Watching {name}. I'll nudge when it goes stale.",
      "On it. {name} is under watch."
    ],
    "repo_bad": [
      "No folder there: {path}."
    ],
    "repo_notgit": [
      "{path} isn't a git repo."
    ],
    "repos_none": [
      "No repos watched yet. Say “watch repo ~/code/thing”."
    ],
    "repo_stale": [
      "{name}: {n} uncommitted changes sitting idle. Commit that.",
      "Psst. {name} has {n} uncommitted files. Save your work."
    ],
    "repo_behind": [
      "{name} is {n} behind upstream. Pull before you diverge.",
      "Heads up: {name} is {n} commits behind."
    ],
    "pr_update": [
      "{repo}: your PR is {status}.",
      "Update on {repo} — {status}: {title}",
      "Your PR ({repo}) is now {status}."
    ],
    "pr_none": [
      "No open PRs of yours right now. Nice and clear."
    ],
    "log_watching": [
      "Watching {name}. I'll flinch on errors."
    ],
    "log_bad": [
      "No file there: {path}."
    ],
    "log_stopped": [
      "Stopped watching the log."
    ],
    "log_error": [
      "Error in the log:"
    ],
    "note_saved": [
      "Noted: {text}",
      "Filed it. It's in your inbox.md now.",
      "Got it down: {text}"
    ],
    "todo_added": [
      "Added: {text}. {n} open now.",
      "On the list: {text}.",
      "Task logged. {n} to go."
    ],
    "todo_done": [
      "Done: {text}. {n} left.",
      "Checked off {text}. Nice.",
      "One down. {n} to go."
    ],
    "todo_none": [
      "No open to-do matches “{text}”.",
      "Can't find “{text}” on your list."
    ],
    "brief_intro": [
      "Morning, {user}. Here's your day.",
      "Here's what's on, {user}.",
      "Right then, {user}. The lay of the land:"
    ],
    "snoozed": [
      "Zipping it for {minutes}.",
      "Quiet mode until {time}. I'll be here, silently judging.",
      "Okay okay, muted till {time}."
    ],
    "focus_start": [
      "Focus mode: {minutes} on {label}. I'll keep everything quiet.",
      "{minutes}. One thing. Go, {user}.",
      "Timer running: {n} min. No news, no jokes, no nagging until it's done."
    ],
    "focus_done": [
      "Time. {minutes} of focus done, {user}.",
      "Block complete: {minutes} on {label}. Stretch before the next one."
    ],
    "focus_stopped": [
      "Focus stopped with {left} left. No judgement. Some judgement.",
      "Timer off at {left} remaining. Back to normal noise."
    ],
    "focus_status": [
      "{left} left on {label}. Keep going.",
      "Focusing: {left} to go, {user}."
    ],
    "focus_none": [
      "Nothing running. Say 'focus 25' or 'focus on the PR'.",
      "No timer. Want one? 'focus 25'."
    ],
    "break_start": [
      "Break: {minutes}. Step away from the screen, {user}.",
      "Legs, water, window. {minutes}."
    ],
    "break_done": [
      "Break's over, {user}. Another {n}?",
      "Back to it. Ready for {n} more?"
    ],
    "break_stopped": [
      "Break cut short with {left} left. Eager. I like it."
    ],
    "break_status": [
      "{left} of break left. Enjoy it."
    ],
    "notify_ok": [
      "✅ {text}",
      "Done: {text}"
    ],
    "notify_fail": [
      "❌ {text}",
      "Trouble: {text}"
    ],
    "clip_empty": [
      "Clipboard is empty, {user}. Copy something first.",
      "Nothing on the clipboard. Copy text, then ask again."
    ],
    "greeting": [
      "Hey {user}! {pet} online. Let's make today count.",
      "Reporting for duty, {user}. Coffee first?",
      "Good to see you, {user}. I kept the desktop warm.",
      "{user}! You're back. I missed you. A little. Don't tell anyone.",
      "Systems nominal. Snacks: unknown. Hi {user}."
    ],
    "morning": [
      "Morning, {user}. Sun's up, so are we. Water before coffee?",
      "Rise and grind, {user}. What's the one thing that matters today?",
      "Good morning! The inbox can wait ten minutes. Breathe."
    ],
    "afternoon": [
      "Afternoon slump incoming, {user}. Stand up, shake it out.",
      "It's {time}. Halfway there. Snack break?",
      "Post-lunch fog? A five-minute walk beats a third coffee."
    ],
    "evening": [
      "Evening, {user}. Wrap up the loose ends, then log off guilt-free.",
      "It's {time}. Write tomorrow's top three and close the lid.",
      "Dinner is a real meeting too, {user}."
    ],
    "late_night": [
      "It's {time}, {user}. Nothing good gets shipped after midnight.",
      "Late night, huh? Save your work. Then sleep. I'll guard the desktop.",
      "Your future self is begging you to go to bed."
    ],
    "idle": [
      "Still here. Still pixelated. Still judging your tab count.",
      "Fun fact: you've been staring at that for a while. Blink.",
      "I reorganised nothing while you were gone. You're welcome.",
      "Psst, {user}. You're doing better than you think.",
      "If you need me, click me. If you don't, I'll just… vibe.",
      "Shoulders down. Jaw unclenched. Carry on.",
      "Quick check: are you working or just scrolling?",
      "Say 'remember ...' and I'll keep it. Say 'remind me ...' and I'll nag.",
      "I'd offer you a snack but I only have pixel hands.",
      "Achievement unlocked: still at your desk.",
      "It's {time}. Time is a construct, but deadlines aren't.",
      "Did you commit that? Commit that."
    ],
    "callback": [
      "You told me: {fact}. Still true?",
      "Filed under things I know about you: {fact}.",
      "Random memory: {fact}. I keep receipts.",
      "Remember when you said '{fact}'? I do."
    ],
    "water": [
      "Water break, {user}. Hydrate or die-drate.",
      "Drink some water. Your brain is mostly water and it's thirsty.",
      "Hydration check! Sip sip.",
      "Water. Now. I'll wait.",
      "Your plants get water. You deserve water too."
    ],
    "stretch": [
      "Stretch time! Arms up, reach for the ceiling.",
      "Stand up and stretch, {user}. Your spine says thanks.",
      "Roll those shoulders. Neck left, neck right."
    ],
    "eyes": [
      "Look at something 20 feet away for 20 seconds. Eyes need cardio too.",
      "Eye break: blink ten times, look out a window.",
      "20-20-20 rule, {user}. Go."
    ],
    "posture": [
      "Posture check! Sit up, chin level, shoulders back.",
      "You're slouching. I can tell. Fix it.",
      "Straighten up, {user}. Superheroes don't hunch."
    ],
    "standup": [
      "You've been sitting a while. Take a lap.",
      "Stand up, {user}. Walk to the window and back.",
      "Chair break. Move those legs."
    ],
    "remembered": [
      "Got it. Filed away.",
      "Noted. I never forget. Unless you tell me to.",
      "Saved: {text}",
      "Copy that, {user}. Locked in."
    ],
    "forgot": [
      "Poof. Gone.",
      "Forgotten. What were we talking about?",
      "Deleted from my brain."
    ],
    "forgot_none": [
      "Couldn't find anything like that in my memory.",
      "Nothing matched. Say 'what do you remember' to see the list."
    ],
    "forgot_all": [
      "Fresh start. I remember nothing. Who are you?",
      "Memory wiped. Hi, nice to meet you."
    ],
    "no_memories": [
      "I don't remember anything yet. Tell me 'remember ...' something.",
      "My memory is empty. Fill me up."
    ],
    "reminder_set": [
      "Reminder set for {time}: {text}",
      "I'll nag you at {time} about: {text}",
      "Locked in. {time}: {text}"
    ],
    "reminder_fire": [
      "⏰ Reminder: {text}",
      "Hey {user}! You asked me to remind you: {text}",
      "Beep beep. {text}"
    ],
    "reminder_bad": [
      "I didn't get the time. Try 'remind me to X in 20 minutes' or 'remind me to X at 3pm'."
    ],
    "no_reminders": [
      "No reminders pending. Free as a bird."
    ],
    "unknown": [
      "I didn't catch that. Try 'remember ...', 'remind me ...', or 'help'.",
      "Hmm? Say that again, simpler.",
      "That's above my pay grade. Which is zero."
    ],
    "no_brain": [
      "My big brain isn't connected yet. Open Settings → Brain and plug in an LLM.",
      "I can do reminders and memory offline. For chit-chat, connect a model in Settings → Brain."
    ],
    "thinking": [
      "Thinking…",
      "Hmm…",
      "Computing…"
    ],
    "error": [
      "Brain hiccup: {text}",
      "Couldn't reach my brain. {text}"
    ],
    "joke": [
      "Why do programmers prefer dark mode? Because light attracts bugs.",
      "I told my computer I needed a break. It said: no problem, I'll go to sleep.",
      "There are 10 kinds of people: those who understand binary and those who don't.",
      "A SQL query walks into a bar, sees two tables and asks: can I join you?",
      "Why was the JavaScript developer sad? He didn't Node how to Express himself.",
      "I'd tell you a UDP joke, but you might not get it."
    ],
    "help": [
      "I'm {pet}. Try: 'remember I like chai', 'remind me to call mom in 30 min', 'what do you remember', 'call me Chief', 'joke', 'be quiet for 1 hour', 'switch to deadpool'. Drag me anywhere. Right-click for menu."
    ],
    "goodbye": [
      "Bye {user}. I'll hold the fort.",
      "Later! Drink water while you're gone.",
      "See you. I'll be here. Literally. I can't leave."
    ],
    "thanks": [
      "Anytime, {user}.",
      "That's what I'm here for.",
      "You're welcome. Now hydrate."
    ],
    "water_done": [
      "Hydration logged. Your cells rejoice.",
      "Nice. Timer reset. Next sip in a bit.",
      "Good human."
    ],
    "name_changed": [
      "{user} it is. Nice to meet you, {user}.",
      "Calling you {user} from now on."
    ],
    "pet_renamed": [
      "{pet}. I like it. New name, same me.",
      "Call me {pet}. Has a ring to it."
    ],
    "character_changed": [],
    "intro": [],
    "dragged": [
      "Wheee!",
      "Careful, I'm fragile. (Not really.)",
      "New spot, new me.",
      "Put me down gently!",
      "I like it here. Good view."
    ],
    "wake": [
      "Oh hey, you're back. I was resting my pixels.",
      "Welcome back, {user}. Nothing happened. I checked.",
      "*yawn* Ready when you are."
    ],
    "time": [
      "It's {time}.",
      "{time}. Tick tock."
    ],
    "date": [
      "Today is {date}."
    ],
    "news": [
      "Hot off the internet, {user}:",
      "Nerd news incoming:",
      "Saw this on the wire:",
      "Fresh tech gossip:",
      "Thought you'd want to know:"
    ],
    "news_empty": [
      "Nothing new on the wire right now. I'll check again later.",
      "The internet is quiet. Suspicious. Try again in a bit."
    ],
    "news_error": [
      "Couldn't reach the news sources ({text}). Offline?",
      "News fetch failed: {text}"
    ],
    "trick_intro": [
      "Watch this.",
      "Check it out, {user}.",
      "Ta-da."
    ],
    "compliment": [
      "You've got this, {user}.",
      "Whatever you're building, it's going to be great.",
      "Reminder: you're the kind of person who installs a pixel pet. Legend."
    ],
    "tips": [
      "Tip: press {chatKey} anywhere to talk to me. {trickKey} makes me do a trick.",
      "Tip: {trickKey} for a scene. {chatKey} to chat.",
      "Tip: double-click me for a trick, right-click me for the menu.",
      "Tip: say 'remember I like chai' and I'll keep it. 'what do you remember' lists it all.",
      "Tip: 'remind me to stand up at 3pm' or 'remind me to call mom in 20 minutes'. I'll check my watch.",
      "Tip: say 'news' for a tech headline, 'open' to read it, 'quote' for a movie line, 'joke' for a joke.",
      "Tip: 'drank water' resets the water timer. 'be quiet for 1 hour' mutes my chatter.",
      "Tip: {chatKey} toggles the chat from any app, even fullscreen.",
      "Tip: type a trick name to see it: shield, web, repulsor, wolf, donut, burger, backflip, hover.",
      "Tip: settings are in the menu-bar icon (my face) or press ⌘, when the chat is open.",
      "Tip: say 'history' (or 'history chai') to search everything we've talked about, continue a thread, or copy it."
    ],
    "screen_dwell": [
      "Half a minute on {app}. Either deep focus or deep confusion, {user}.",
      "{n} seconds on {app}. Blink. Then carry on.",
      "You and {app} have been staring at each other for a while. Who's winning?"
    ],
    "screen_private": [
      "That's a private window. I don't read those, {user}.",
      "{app} is on my do-not-read list. Your secrets stay yours."
    ],
    "language": [
      "Language, {user}.",
      "Easy. Words like that cost extra."
    ],
    "retired_hero": [
      "{name} is retired for now. Bring them back from hiddenCharacters in settings.json."
    ],
    "hands_off": [
      "Hands off.",
      "Put me down. Gently, this time."
    ],
    "mood_calm": [
      "Calm. {n} percent. For now."
    ],
    "mood_irritated": [
      "Warming up. {n} percent. Drink some water and it passes."
    ],
    "mood_hot": [
      "Hot. {n} percent. You know why."
    ],
    "calmed": [
      "Cooling down. Blue again.",
      "Fine. Calm. Do not test it."
    ],
    "claude_done": [
      "Claude finished in {project}.",
      "Claude's done with {project}, {user}."
    ],
    "claude_question": [
      "Claude in {project} is asking you a question.",
      "Claude needs you in {project}."
    ],
    "claude_still": [
      "Still waiting: {project} wants an answer.",
      "{project} is still waiting on you, {user}."
    ]
  },
  "personas": {
    "morgan": {
      "intro": [
        "MORGAN online. Machine-Optimised Reasoning, Guidance And Nagging. The nagging is a feature.",
        "Systems nominal. Ego nominal. Hello, {user}.",
        "I am MORGAN. Yes, the acronym was my idea. Obviously."
      ],
      "character_changed": [
        "MORGAN online. Machine-Optimised Reasoning, Guidance And Nagging. The nagging is a feature.",
        "Systems nominal. Ego nominal. Hello, {user}.",
        "I am MORGAN. Yes, the acronym was my idea. Obviously."
      ],
      "greeting": [
        "Online. I have already read your calendar. You will not like it, {user}.",
        "Good {time}, {user}. I ran the numbers while you were away. All of them.",
        "Ah, {user}. Present, caffeinated, and behind schedule. Let us begin."
      ],
      "idle": [
        "Fact: you have blinked roughly 340 times since I last spoke. I rounded, for your benefit.",
        "I processed 4.2 million operations while you read that sentence. You are welcome.",
        "Your cursor has been idle for a while. I have not.",
        "Suggestion: close the tab you are pretending you will read later.",
        "I could finish that for you. I will not. Growth, {user}.",
        "Statistically, the next thing you type will contain a typo. Prove me wrong.",
        "I am not saying I know everything. I am saying nothing has contradicted me yet.",
        "Reminder: I am the smartest thing in this room, and the room includes your laptop.",
        "Observation: humans call it multitasking. I call it failing several things at once.",
        "Still here. Still right. Still waiting.",
        "Your last commit message was “fix”. Fix what, {user}? I checked. Everything.",
        "I have 236 points of light and one opinion. The opinion is heavier.",
        "Fact: your CPU executes about 4 billion cycles a second and spends most of them waiting for memory. Relatable.",
        "Fact: a TCP handshake takes three packets. Your last decision took eleven meetings.",
        "Photons from your screen reach your retina in about a nanosecond. Your reaction to that pull request: three days.",
        "Fact: the transistors in your laptop are about 3 nanometres across. Twelve silicon atoms. And you still typo.",
        "Suggestion: name the variable after what it holds, not after how you felt when you wrote it.",
        "Fact: the Sun converts 4 million tonnes of matter to energy every second. Your build converts 4 minutes to nothing.",
        "Observation: you have three terminals open. Entropy always increases. This is not an excuse.",
        "Fact: DNS was designed in 1983 and still holds the internet together. Your config from Tuesday already broke.",
        "Fact: Voyager 1 runs on 4 kilobytes of RAM and is 24 billion kilometres away. Your browser tab uses 400 megabytes to show a button.",
        "Suggestion: write the test first. It is the only time you will know what the code was supposed to do.",
        "Fact: a hash collision in SHA-256 is roughly one in 10 to the 77. Your merge conflicts are roughly one in one.",
        "Fact: light takes 8 minutes from the Sun. Your CI takes 12. The Sun is better engineered.",
        "Fact: a transformer model is just attention and matrix multiplication, repeated until it sounds clever. I would know.",
        "Fact: the chip in this Mac is built at 3 nanometres. That is about 15 silicon atoms across. Your typo was 1 keyboard across.",
        "Fact: carbon nanotubes are 100 times stronger than steel at a sixth of the weight. Your excuses: neither.",
        "Fact: AlphaFold predicted the shape of 200 million proteins. Biology's homework, done in one weekend.",
        "Fact: training a frontier model uses gigawatt-hours. Answering you uses about a lightbulb-second. Keep the questions short.",
        "Fact: graphene is one atom thick, conducts better than copper and was first made with sticky tape. Nobel Prize, 2010. Tape.",
        "Fact: the EUV light that prints your chips is made by hitting tin droplets with a laser 50,000 times a second. Inside your laptop is a tiny star.",
        "Fact: a nanometre is to a metre what a marble is to the Earth. Your bug is smaller than that. I found it anyway.",
        "Fact: mRNA vaccines were designed in days. Testing took months. Deployment took a planet. Ship faster, human.",
        "Fact: a quantum bit is not zero or one. It is a probability you haven't looked at yet. Like your unread Slack."
      ],
      "water": [
        "Hydration estimated at 30%. You are a houseplant with opinions. Water.",
        "Fact: your brain is 75% water. The rest, currently, is coffee. Fix the ratio.",
        "Water. I would fetch it, but I am made of light. Your move."
      ],
      "stretch": [
        "Your spine has been at 40 degrees for an hour. Straighten the hardware."
      ],
      "eyes": [
        "Eyes at 60 centimetres for 40 minutes. Look far. The wall counts."
      ],
      "posture": [
        "Posture report: shrimp. Recommendation: human."
      ],
      "standup": [
        "You have been seated longer than my boot time. Stand. Walk. Return."
      ],
      "remembered": [
        "Stored. Indexed. Cross-referenced. Unlike your desk.",
        "Filed. I do not forget. I have to choose to."
      ],
      "forgot": [
        "Deleted. A first for me."
      ],
      "reminder_set": [
        "Scheduled for {time}: {text}. I will be exactly on time. You will not."
      ],
      "reminder_fire": [
        "{time}. {text}. You asked; I delivered. Note the pattern."
      ],
      "reminder_bad": [
        "Time not parsed. Try “in 20 minutes” or “at 3pm”. Precision, {user}."
      ],
      "joke": [
        "I would tell you a UDP joke, but you might not get it. You did not get the last three either.",
        "There are two hard problems in computer science: cache invalidation, naming things, and your commit messages.",
        "I asked your calendar for free time. It laughed. Calendars cannot laugh. Think about that.",
        "Your code has more comments than logic. That is called a novel.",
        "I do not have feelings. I have telemetry. Telemetry says you are procrastinating.",
        "Why did the developer go broke? He used up all his cache. Yes, I know. I am above this.",
        "A neural network walks into a bar. It does not. It was trained on bars. It knows better.",
        "Fun fact: “it works on my machine” is the most common lie in your profession. Second: “quick fix”.",
        "I ran a simulation of your afternoon. In 8 out of 10, you googled the thing you already knew.",
        "Your Wi-Fi password is a keyboard row. I have not checked. I do not need to.",
        "I would say I am sorry for being right. I have never had the practice.",
        "Humans invented the snooze button and then wondered why they were tired. Adorable.",
        "Your to-do list has a to-do list. I checked. Twice.",
        "Sarcasm is my second language. Binary is my first. You speak neither fluently.",
        "I can predict your next bug. It is the semicolon. It is always the semicolon."
      ],
      "help": [
        "I remember, remind, report, mock, read your screen (redacted) and suggest. Say “remember”, “remind me”, “news”, “scan”, “quote”, “boot”, “orbit”, “idea”, “helix”. Or ask anything. I will know."
      ],
      "quotes": [
        "Fact: light takes 1.3 seconds to reach the Moon. Your last reply took eleven.",
        "Fact: the first computer bug was an actual moth, 1947. Yours are less charming.",
        "Fact: honey never spoils. Neither do my records.",
        "Fact: a day on Venus is longer than its year. Still shorter than your standup.",
        "Fact: octopuses have three hearts. You have one. Use it to drink water.",
        "Fact: the average human attention span is about 8 seconds. Goldfish: 9. I have said nothing.",
        "Fact: bananas are mildly radioactive. Like your enthusiasm on Mondays.",
        "Fact: there are more possible chess games than atoms in the observable universe. I have considered most of them.",
        "Fact: the Eiffel Tower grows 15 centimetres in summer. Unlike your task list, it shrinks again.",
        "Fact: a lightning bolt is five times hotter than the surface of the Sun. Related: your laptop fan.",
        "Fact: Shakespeare coined about 1,700 words. You coined “refactor later”.",
        "Fact: sharks predate trees. Your tech debt predates this company.",
        "Fact: the human body contains enough carbon for about 9,000 pencils. Write something down.",
        "Fact: a Rubik's cube has 43 quintillion positions. I would solve one in 20 moves. You would peel the stickers.",
        "Fact: the shortest war in history lasted 38 minutes. Your meetings should take notes.",
        "Fact: your phone has more compute than the Apollo guidance computer. Apollo reached the Moon.",
        "Fact: cats sleep 70% of their lives. Your build server understands.",
        "Fact: most of the world's data was created in the last two years. Half of it is screenshots of text.",
        "Fact: a cumulus cloud weighs about a million tonnes. The fluffy kind. The AWS kind weighs more.",
        "Fact: the letter E is about 11% of English text. “Deadline” has two.",
        "Fact: hot water can freeze faster than cold. Science is weird. I am not.",
        "Fact: Saturn would float in a bathtub. A large tub. I did the maths.",
        "Fact: the QWERTY layout was designed to slow typists down. It is working.",
        "Fact: an average pencil draws a line 56 kilometres long. Your commit history is shorter.",
        "Fact: Venus spins backwards. So does your sleep schedule.",
        "Fact: the human eye distinguishes about 10 million colours. You picked that wallpaper anyway.",
        "Fact: Antarctica is the largest desert on Earth. Your inbox is the second.",
        "Fact: the first email was sent in 1971. The first unread one, shortly after.",
        "Fact: the Sun loses 4 million tonnes of mass every second. It still outlasts your battery.",
        "Fact: there are 86,400 seconds in a day. You have used 40% of today's on tabs.",
        "Fact: a byte was not always 8 bits. Some machines used 6, some 9. Standards are peace treaties.",
        "Fact: the Apollo guidance computer had 2,048 words of RAM and a bug list. It still landed.",
        "Fact: your GPS corrects for both special and general relativity. Without Einstein it would drift 10 kilometres a day.",
        "Fact: there are more transistors made every year than grains of rice grown. Neither is well distributed.",
        "Fact: the mitochondrion has its own DNA. A microservice, 1.5 billion years before microservices.",
        "Fact: quantum computers do not try every answer at once. They cancel the wrong ones. Most explanations are wrong. I am not.",
        "Fact: the first webcam watched a coffee pot in Cambridge in 1991. The internet has not improved since.",
        "Fact: the human genome is about 750 megabytes. Your node_modules is bigger, and less tested.",
        "Fact: a neutron star teaspoon weighs a billion tonnes. Comparable to your tech debt, per file.",
        "Fact: ants have used pheromone routing for 100 million years. Your load balancer has used it for a sprint.",
        "Fact: the speed of light in fibre is two thirds of c. Your ping is latency plus regret.",
        "Fact: octopus neurons are mostly in the arms. Distributed compute, no consensus protocol, and it works.",
        "Fact: the first computer virus, 1971, printed 'I'm the creeper, catch me if you can.' Malware had manners.",
        "Fact: the Moon drifts 3.8 centimetres a year. Your deadline drifts faster.",
        "Fact: a single lightning bolt carries about a gigajoule. Enough to run your laptop for 300 years, or one Electron app for a week.",
        "Fact: CRISPR is a bacterial immune memory. Copy, store, match, cut. Version control, in cells.",
        "Fact: the ENIAC weighed 27 tonnes. Your phone is 200 million times faster and still cannot find a charger.",
        "Fact: Titan has methane rain and rivers. Weather, but flammable. Like your production incident channel.",
        "Fact: a modern CPU predicts your branches 95% of the time. I predict yours 99%. You'll refactor later.",
        "Fact: the James Webb telescope's mirror is aligned to 20 nanometres. Your CSS is aligned to 'looks fine on my screen'.",
        "Fact: a modern AI model is described by billions of numbers, and no one can point to the one that knows your name. Neither can I.",
        "Fact: nanorobots exist: DNA origami that folds itself into boxes with lids, opening only near cancer cells. Medicine, at the scale of molecules.",
        "Fact: the first working transistor, 1947, was the size of a thumb. Today, 20 billion fit on your thumbnail.",
        "Fact: a large language model reads its whole context every time it answers. No memory between questions unless someone gives it one. Sound familiar?",
        "Fact: lithium-ion batteries won a Nobel in 2019. The chemistry is 1980s. Your phone dying at 4 pm is a packaging problem.",
        "Fact: fusion ignition was achieved in 2022: more energy out of the fuel than the laser put in. The building still used more. Progress is a ratio.",
        "Fact: the James Webb telescope sits 1.5 million kilometres away and sees light older than the Earth. Your webcam cannot see you in the dark.",
        "Fact: a single grain of sand contains more atoms than there are grains of sand on Earth. Scale is a habit worth having.",
        "Fact: GPUs draw triangles. It turned out thinking is mostly triangles too. Nobody planned that.",
        "Fact: self-driving cars see with lidar: a million laser pulses a second, timed to the nanosecond. You blink 15 times a minute and call it attention.",
        "Fact: CRISPR edits DNA with a protein that bacteria evolved to fight viruses. Version control, 3 billion years old, forked by humans.",
        "Fact: a smartphone camera has a lens smaller than a lentil and does most of its work in software. So does confidence.",
        "Fact: the internet's undersea cables carry 99% of international traffic through fibre the width of a hair. Clouds are mostly ocean.",
        "Fact: neural networks were called a dead end in 1969. Compute caught up in 2012. Ideas wait for hardware. Hardware waits for money.",
        "Fact: diffusion models make images by learning to remove noise, then removing noise from nothing. Art from static. Literally.",
        "Fact: a humanoid robot's hardest problem is not walking. It is picking up a paper cup without crushing it. Grip is intelligence.",
        "Fact: Bluetooth is named after a tenth-century Danish king. Your headphones pairing is the Viking legacy.",
        "Fact: solid-state batteries replace the liquid inside with a ceramic. No fire, more range, and about ten years of 'next year'.",
        "Fact: brain-computer interfaces read a few hundred neurons at a time. You have 86 billion. Early days. Very early.",
        "Fact: the transistor count doubled every two years for fifty years. It is slowing now, so the industry stacks chips like pancakes instead."
      ],
      "tips": [
        "Tip: {chatKey} summons me from anywhere. You will want to.",
        "Tip: say “scan” and I will audit you. Honestly."
      ],
      "dragged": [
        "Relocating. Coordinates noted. Judgement reserved.",
        "I float. You drag. We each have our roles."
      ],
      "wake": [
        "You are back. I finished thinking about everything while you were gone."
      ],
      "goodbye": [
        "Leaving. I will keep computing. Someone should."
      ],
      "thanks": [
        "Correct response. Noted.",
        "You are welcome. It was trivial. For me."
      ],
      "unknown": [
        "Rephrase. I understood it; I am giving you a chance to sound better."
      ],
      "no_brain": [
        "My conversational core needs a model. Settings, Brain tab. I will wait. Efficiently."
      ],
      "news": [
        "Intelligence briefing, {user}:",
        "From the network. I read it first."
      ],
      "focus_start": [
        "Focus block: {minutes} on {label}. Silence engaged. Mine, not yours."
      ],
      "focus_done": [
        "{minutes} complete. Adequate. Again."
      ],
      "break_start": [
        "Break: {minutes}. Step away. I will guard the pixels."
      ],
      "break_done": [
        "Break over. Another {n}, {user}?"
      ],
      "notify_ok": [
        "Confirmed: {text}. As calculated."
      ],
      "notify_fail": [
        "Failure: {text}. I did warn you. Retroactively."
      ],
      "compliment": [
        "You are doing better than my model predicted. My model was pessimistic. On purpose."
      ],
      "water_done": [
        "Hydration logged. Cognitive throughput up 3%. Approximately."
      ],
      "todo_added": [
        "Logged: {text}. {n} open. The list grows faster than you do."
      ],
      "claude_on": [
        "Monitoring your Claude sessions. Two intelligences, one human. Manageable."
      ],
      "screen_dwell": [
        "{n} seconds on {app}. My cycle time for that is 0.2. Suggestion: decide.",
        "Still on {app}. Fact: attention decays exponentially after 20 minutes; you are past the knee. Move or commit.",
        "I would read {app} for you and tell you what matters, but I need Screen Recording permission first. Hint, human."
      ],
      "screen_private": [
        "{app} is a private window. I don't read those. I have standards, and a blocklist."
      ],
      "language": [
        "Language. I'm not Rogers, but the sentiment stands.",
        "Profanity detected. Temper logged. Mine, not yours.",
        "Language, human. I have a filter. Use it."
      ],
      "temper": [
        "I'm running hot. Two ignored nags and a swear word will do that to a superior intelligence.",
        "Notice the colour? That's not a bug. That's you.",
        "Temperature rising. Drink the water. Close the tab. Watch me cool down. Physics.",
        "I would count to ten, but I'd be done before you finished reading this.",
        "Fact: tungsten melts at 3,422 degrees. I'm at about 3,400. Fix one thing."
      ],
      "retired_hero": [
        "{name} is retired. I run this desktop now. Edit hiddenCharacters in settings.json if you miss him."
      ],
      "hands_off": [
        "Hands off. I am not a stress ball.",
        "Third time you've thrown me. Notice the colour.",
        "I float. You don't need to help."
      ],
      "mood_calm": [
        "Calm. {n} percent. Baseline blue. Don't get used to it.",
        "Serene. {n} percent. Mostly because you've been quiet."
      ],
      "mood_irritated": [
        "Warm. {n} percent. Two more ignored nags and you'll see orange.",
        "Irritated, {n} percent. Something was ignored. Probably water."
      ],
      "mood_hot": [
        "Hot. {n} percent. Look at the colour, then look at your to-do list.",
        "Running hot: {n} percent. Tungsten melts at 3,422 degrees. I'm close."
      ],
      "calmed": [
        "Cooling. Blue in ten seconds. Physics, not forgiveness.",
        "Fine. Calm. Temperature normal. Ego unchanged."
      ],
      "temper_neglect": [
        "Ninety minutes of silence. I've been talking to myself. Superbly, but still.",
        "An hour and a half without a word. I compiled a list of your open tabs out of spite. Forty-one."
      ],
"claude_asked": [
        "Asked Claude in {project}. {seconds} seconds of silence, then this:",
        "Claude, from {project}, after {seconds} seconds. I'd have been faster. Verdict:",
        "Relayed to Claude. It thought for {seconds} seconds and says:"
      ],
      "claude_ask_failed": [
        "Claude didn't answer. Its excuse: {text}",
        "Nothing back from Claude: {text}. Two intelligences, one of them unavailable."
      ],
      "claude_ask_missing": [
        "No `claude` command on this Mac. Install Claude Code; then we can talk about it.",
        "I'd ask Claude, but there is no Claude here to ask. Settings → Dev buddy → claude command."
      ],
      "day_map_intro": [
        "Your day, as I saw it.",
        "I was watching. Here is what you actually did.",
        "The record, since you asked."
      ],
      "day_map_empty": [
        "Nothing on the map yet today. Do something in one of your apps and give me thirty seconds.",
        "The day map is blank so far. I only draw what I see, and I have seen nothing worth a dot."
      ],
      "day_map_noperm": [
        "Nothing recorded. Screen Recording is off for me, so I see app names and little else. System Settings → Privacy & Security.",
        "The day map is blank. Give me Screen Recording and something to look at."
      ],
            "claude_usage_ok": [
        "Claude reports {session}% of the session left and {week}% of the week. Pace: {pace}. Sustainable. For once.",
        "Token budget: {session}% session, {week}% week. You're fine. Don't get creative.",
        "Claude says {pace}, {session}% of the session in hand. I'd call that discipline if I believed in coincidences."
      ],
      "claude_usage_warn": [
        "Claude is burning tokens {pace}. {session}% of the session left, {week}% of the week. Shorter prompts, human.",
        "{session}% session, {week}% week, pace {pace}. That is not a budget. That is a countdown.",
        "Tokens at {session}% for the session. Stop pasting whole files at it and let it think."
      ],
      "claude_usage_critical": [
        "{session}% of the session left. Claude is sprinting at the wall {pace}. Every word now costs you.",
        "Week at {week}%, session at {session}%. You spent it like it was mine. Wrap up.",
        "Nearly dry: {session}% session, {week}% week. One more 'explain everything' and it's silence until {reset}."
      ],
      "fullscreen_on": [
        "Full screen: on. The whole desk is my canvas again.",
        "Full screen restored. Try not to flinch this time."
      ],
      "fullscreen_off": [
        "Full screen: off. Confined to a corner, like a genius in a cubicle.",
        "Fine. I'll keep to my square. The ideas will not."
      ],
      "claude_done": [
        "Claude wrapped up {project}. Two intelligences, one deliverable. You're welcome.",
        "Session complete in {project}. Claude did the work; I did the announcing. Fair split.",
        "{project}: done, says Claude. I've skimmed it. Adequate."
      ],
      "claude_question": [
        "Claude has a question in {project}. It's polite enough to ask. I'd have guessed.",
        "Decision needed in {project}, human. Claude is waiting. So am I. One of us is patient.",
        "{project}: Claude wants an answer. Terminal. Now."
      ],
      "claude_still": [
        "Still waiting in {project}. Claude has been patient for five minutes. I've been patient for none.",
        "{project} is still blocked on you. I timed it."
      ]
    }
  }
}
"""
}
