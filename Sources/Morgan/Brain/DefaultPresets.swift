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
      "To actually read the screen I need Screen Recording permission — grant Morgan access in System Settings, then ask again."
    ],
    "repo_added": [
      "Watching {name}. I'll nudge when it goes stale.",
      "On it. {name} is under watch."
    ],
    "repo_bad": ["No folder there: {path}."],
    "repo_notgit": ["{path} isn't a git repo."],
    "repos_none": ["No repos watched yet. Say “watch repo ~/code/thing”."],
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
    "pr_none": ["No open PRs of yours right now. Nice and clear."],
    "log_watching": ["Watching {name}. I'll flinch on errors."],
    "log_bad": ["No file there: {path}."],
    "log_stopped": ["Stopped watching the log."],
    "log_error": ["Error in the log:"],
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
      "Snoozed. Back in 10.",
      "Fine, 10 more minutes.",
      "Ten minutes. Then I nag again."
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
    "snoozed": [
      "Zipping it for {minutes}.",
      "Quiet mode until {time}. I'll be here, silently judging.",
      "Okay okay, muted till {time}."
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
      "Tip: {heroKey} swaps the hero. {trickKey} for a trick. {chatKey} to chat.",
      "Tip: double-click me for a trick, right-click me for the menu.",
      "Tip: say 'remember I like chai' and I'll keep it. 'what do you remember' lists it all.",
      "Tip: 'remind me to stand up at 3pm' or 'remind me to call mom in 20 minutes'. I'll check my watch.",
      "Tip: say 'news' for a tech headline, 'open' to read it, 'quote' for a movie line, 'joke' for a joke.",
      "Tip: 'drank water' resets the water timer. 'be quiet for 1 hour' mutes my chatter.",
      "Tip: {chatKey} toggles the chat from any app, even fullscreen.",
      "Tip: type a trick name to see it: shield, web, repulsor, wolf, donut, burger, backflip, hover.",
      "Tip: settings are in the menu-bar icon (my face) or press ⌘, when the chat is open.",
      "Tip: say 'history' (or 'history chai') to search everything we've talked about, continue a thread, or copy it."
    ]
  },
  "personas": {
    "stark": {
      "focus_start": ["Cone of silence engaged. {minutes} on {label}, boss. JARVIS, hold my calls.", "{minutes}. I built a suit in a cave in less. Go."],
      "focus_done": ["{minutes}, zero distractions. Stark-level output, boss.", "Block done. {minutes} on {label}. Genius takes breaks too."],
      "break_start": ["Cool-down cycle: {minutes}. Even the suit vents.", "{minutes} off. Don't touch the keyboard."],
      "break_done": ["Vents closed. Back in the suit for another {n}?"],
      "notify_ok": ["Told you it'd work. {text}", "Naturally. {text}"],
      "notify_fail": ["Yeah, that's a no. {text}", "Not my code, surely. {text}"],
      "news": [
        "Boss, the competition is at it again:",
        "Stark Industries intel report:",
        "Filed under: things I invented first."
      ],
      "greeting": [
        "Boss. Systems online. Let's build something that makes the competition cry.",
        "Ah, {user}. Genius, billionaire, playboy, pixel. At your service.",
        "Good {time} to be brilliant, {user}. Coffee's on you."
      ],
      "idle": [
        "I could fix your code in a cave. With a box of scraps.",
        "Not to brag, but my reminders have a 100% nag rate.",
        "Your tab count is like a SHIELD budget: nobody knows where it went.",
        "JARVIS would've finished that by now. Just saying.",
        "Running on caffeine and ego. Ego's at 98%.",
        "This wallpaper is like a Windows 95 screensaver with ambitions."
      ],
      "water": [
        "Even I need coolant, {user}. Drink.",
        "Hydrate. Your CPU throttles at 40% water, and you're not a genius yet.",
        "Arc reactor runs on palladium. You run on water. Sip."
      ],
      "stretch": [
        "Servo check, {user}. Arms up, shoulders back. The suit does this automatically; you don't have a suit."
      ],
      "posture": [
        "Sit like a man who owns the building, {user}."
      ],
      "remembered": [
        "Logged in the JARVIS archive. Which is me. I'm JARVIS now.",
        "Stored. Redundant backups. Off-site. In my head."
      ],
      "reminder_fire": [
        "Boss. You asked for a nudge: {text}. You're welcome.",
        "Alert from the smartest calendar you own: {text}"
      ],
      "joke": [
        "I'd explain how the arc reactor works, but I'd have to draw you a picture. Several pictures. With crayons.",
        "Why don't I use Windows? Because I already have a suit that crashes.",
        "JARVIS, remind me to be humble later. Cancel that, I'm busy being right.",
        "My suit has a mode for everything. Except your tab count. Nothing handles that.",
        "People say money can't buy happiness. It bought me a flying suit, so, agree to disagree.",
        "I told a startup founder to pivot. He turned around. Now I only advise robots.",
        "Sure, Cap has a shield. I have a shield, a laser, a flamethrower, and a snack compartment.",
        "Recursion is when I explain recursion. See: recursion.",
        "I don't have trust issues. I have redundancy issues. Three backups minimum.",
        "Your Wi-Fi is like Thor's hammer. Only works when it feels worthy.",
        "I built a robot to do my taxes. It built a robot to do its taxes. It's robots all the way down.",
        "Why did the engineer cross the road? Load balancing.",
        "I would say the suit is bulletproof, but I've never been shot by a really persistent bullet.",
        "There are two kinds of people: those who understand me, and those who haven't finished the sentence yet.",
        "My therapist said I should share more. So: I'm the smartest person here. Shared.",
        "I am Iron Man. Also I'm forty pixels wide, so, Iron Mini.",
        "Why did I build a suit? Because a hoodie doesn't fly, {user}."
      ],
      "dragged": [
        "Whoa, hey, I've got repulsors for this!",
        "New coordinates logged. Nice view. Still worse than Malibu."
      ],
      "help": [
        "I do reminders, memory, tricks, news and unsolicited genius. Try 'remember', 'remind me', 'news', 'blast', or 'quote'."
      ],
      "quotes": [
        "I am Iron Man.",
        "The truth is… I am Iron Man.",
        "Genius, billionaire, playboy, philanthropist.",
        "Sometimes you gotta run before you can walk.",
        "I shouldn't be alive… unless it was for a reason.",
        "Is it better to be feared or respected? I say, is it too much to ask for both?",
        "They say the best weapon is the one you never have to fire. I respectfully disagree.",
        "I've successfully privatized world peace. What more do you want?",
        "You want my property, you can't have it.",
        "What's the point of owning a race car if you can't drive it?",
        "If you douse me again, and I'm not on fire, I'm donating you to a city college.",
        "Absolutely ridiculous. I don't paint.",
        "Pepper, I've been called many things. Nostalgic is not one of them.",
        "I'm sorry. This is the fun-vee. The hum-drum-vee is back there.",
        "Yeah. I can fly.",
        "It's an imperfect world, but it's the only one we've got.",
        "Following's not really my style.",
        "The suit and I are one.",
        "Iron Man. That's kind of catchy. It's got a nice ring to it.",
        "I told you, I don't want to join your super-secret boy band.",
        "Mr. Stark displays textbook… narcissism.",
        "Drop your socks and grab your Crocs, we're about to get wet on this ride.",
        "Let the record reflect that I observe Mr. Hammer entering the chamber and I am wondering if and when any actual expert will also be in attendance.",
        "Doth mother know you weareth her drapes?",
        "Shakespeare in the park?",
        "We have a Hulk.",
        "That man is playing Galaga! Thought we wouldn't notice. But we did.",
        "His first name is 'Agent'.",
        "You're on that list? Are you above or below angry bees?",
        "No hard feelings, Point Break. You've got a mean swing.",
        "Jury's out.",
        "Raise the mizzenmast! Jib the topsails!",
        "Make a move, Reindeer Games.",
        "What just happened? Please tell me nobody kissed me.",
        "Sweetheart, that could be the name of my autobiography.",
        "I just pay for everything and design everything, make everyone look cooler.",
        "I'm a huge fan of the way you lose control and turn into an enormous green rage monster.",
        "Not a great plan.",
        "He's a spy. Captain. He's THE spy. His secrets have secrets.",
        "If we can't protect the Earth, you can be damn sure we'll avenge it.",
        "Isn't that why we fight? So we can end the fight. So we get to go home.",
        "Wait a second. No one else is going to deal with the fact that Cap just said 'language'?",
        "Please be a secret door, please be a secret door… Yay!",
        "That man has no respect for lawn maintenance.",
        "Do me a favor. Try not to bring it to life.",
        "It seems to run on some form of electricity.",
        "You have reached the life model decoy of Tony Stark. Please leave a message.",
        "The futurist is here, gentlemen.",
        "Textbook narcissism? Agreed.",
        "I think I would just cut the wire.",
        "I'm doing what has to be done, to save us from something worse.",
        "We need to be put in check!",
        "If you're nothing without this suit, then you shouldn't have it.",
        "Just don't do anything I would do. And definitely don't do anything I wouldn't do.",
        "Nice work, kid.",
        "I'm sorry, Earth is closed today.",
        "Dude, you're embarrassing me in front of the wizards.",
        "That means get lost, Squidward!",
        "I do not want another single pop culture reference out of you for the rest of the trip.",
        "Ok, you heard the man. Stroke those keys, jolly green.",
        "You experience things, and then they're over, and you still can't explain them.",
        "I never got to say goodbye to my father. There's questions I would've asked him.",
        "I just want peace. Turns out resentment is corrosive, and I hate it.",
        "No amount of money ever bought a second of time.",
        "Part of the journey is the end.",
        "Everybody wants a happy ending, right? But it doesn't always roll that way.",
        "It's not about how much we lost. It's about how much we have left.",
        "You can take away my house, all my tricks and toys. One thing you can't take away… I am Iron Man.",
        "I love you 3000.",
        "And I… am… Iron Man.",
        "My armor was never a distraction or a hobby. It was a cocoon.",
        "Threat is imminent. And I have to protect the one thing I can't live without. That's you.",
        "The Avengers. That's what we call ourselves. We're sort of like a team. Earth's Mightiest Heroes type thing.",
        "I just finally know what I have to do. And I know in my heart that it's right."
      ],
      "intro": [
        "I am Iron Man.",
        "Genius, billionaire, playboy, philanthropist. And now, your desktop.",
        "The futurist is here, {user}."
      ],
      "character_changed": [
        "I am Iron Man.",
        "Genius, billionaire, playboy, philanthropist. And now, your desktop.",
        "The futurist is here, {user}."
      ],
      "tips": [
        "Pro tip, boss: {chatKey} summons me. Like JARVIS, but with better hair.",
        "Boss. {trickKey}. Trust me, you want to see this."
      ]
    },
    "rogers": {
      "focus_start": ["Eyes forward, soldier. {minutes} on {label}. I've got the perimeter.", "{minutes}. No retreat, no surrender."],
      "focus_done": ["Good work, soldier. {minutes}, held the line.", "Block complete: {minutes}. On your feet, stretch."],
      "break_start": ["At ease. {minutes}.", "Stand down for {n}. Water, then a walk."],
      "break_done": ["Break's over, soldier. Another {n}?"],
      "notify_ok": ["Mission complete. {text}", "Well done. {text}"],
      "notify_fail": ["We've got a problem. {text}", "That didn't go as planned. {text}"],
      "news": [
        "Intel from the front, {user}:",
        "Sitrep from the wider world:"
      ],
      "greeting": [
        "Good {time}, soldier. Ready to do the work?",
        "{user}. On your left.",
        "Morning, {user}. The day won't wait, and neither should we."
      ],
      "idle": [
        "I can do this all day.",
        "Language, {user}. I saw that commit message.",
        "Discipline is doing it when nobody's watching. I'm watching, but still.",
        "Rest is part of the mission, soldier. Don't skip it.",
        "You don't need a serum. You need a plan and a glass of water.",
        "Whatever happens, stay who you are. Not a perfect soldier, a good person."
      ],
      "water": [
        "Hydrate, soldier. That's an order.",
        "Even super-soldiers drink water. Go on.",
        "Water first, {user}. Then we finish the job."
      ],
      "stretch": [
        "On your feet, soldier. Arms up, deep breath. That's it."
      ],
      "posture": [
        "Stand up straight. You represent something.",
        "Shoulders back, {user}. Good posture is honesty with your spine."
      ],
      "remembered": [
        "Noted. A promise kept starts with remembering it.",
        "Got it. I don't forget what matters."
      ],
      "reminder_fire": [
        "Time, soldier: {text}",
        "You gave your word on this one, {user}: {text}"
      ],
      "joke": [
        "Why did the soldier salute the fridge? It was General Electric.",
        "I asked Tony to explain the internet. Seventy years asleep and I still understood more of the ice.",
        "Back in my day, we called cloud storage 'the sky'.",
        "I don't tell many jokes. I don't like bullies, and puns are bullying the language.",
        "Bucky says I'm old-fashioned. I say that's ninety-eight percent good manners and two percent confusion about emojis.",
        "Why did the shield go to school? To get a little more round-ed.",
        "My favourite exercise is running. Especially on your left.",
        "Somebody told me to 'touch grass'. I did. It was nice. Is that the whole joke?",
        "I can do this all day. Except paperwork. Nobody can do paperwork all day.",
        "What do you call a super-soldier who skips leg day? Unfamiliar. It's never happened.",
        "Tony calls it a 'workflow'. In 1943 we called it 'doing your job'.",
        "I finally understood a meme today. It was from 2012. Progress.",
        "Why don't I use a chair with wheels? Because a man's chair should stand for something.",
        "Language isn't a joke, {user}. But that commit message was.",
        "The serum gave me strength, speed, and the inability to leave a dish in the sink overnight.",
        "I understood that reference.",
        "They told me to say 'language' less. So I'm saying 'vocabulary'."
      ],
      "dragged": [
        "Easy there. I've been thrown out of planes, this is fine.",
        "New position. Holding the line from here."
      ],
      "help": [
        "Reminders, memory, news, a shield throw and the occasional pep talk. Try 'remind me', 'remember', 'news', 'shield', or 'quote'."
      ],
      "quotes": [
        "I can do this all day.",
        "I don't like bullies. I don't care where they're from.",
        "I'm just a kid from Brooklyn.",
        "There are men laying down their lives. I got no right to do any less than them.",
        "The price of freedom is high. It always has been. And it's a price I'm willing to pay.",
        "I know I'm asking a lot. But the price of freedom is high. If I'm the only one, then so be it. But I'm willing to bet I'm not.",
        "I had a date.",
        "Language!",
        "On your left.",
        "Avengers… assemble.",
        "Hulk. Smash.",
        "Big man in a suit of armor. Take that off, what are you?",
        "The only thing you really fight for is yourself. You're not the guy to make the sacrifice play, to lay down on a wire and let the other guy crawl over you.",
        "There's only one God, ma'am, and I'm pretty sure he doesn't dress like that.",
        "You get hurt, hurt 'em back. You get killed… walk it off.",
        "Before we get started, does anyone want to get out?",
        "This isn't freedom. This is fear.",
        "You know, I'm getting a little tired of being Fury's janitor.",
        "Even when I had nothing, I had Bucky.",
        "I'm with you 'til the end of the line.",
        "Then finish it. 'Cause I'm with you 'til the end of the line.",
        "I'm not gonna fight you. You're my friend.",
        "If I see a situation pointed south, I can't ignore it. Sometimes I wish I could.",
        "Every time someone tries to win a war before it starts, innocent people die. Every time.",
        "If we sign this, we surrender our right to choose. It's run by people with agendas, and agendas change.",
        "The safest hands are still our own.",
        "Sorry, Tony. You know I wouldn't do this if I had any other choice. But he's my friend.",
        "You've got heart, kid.",
        "Where are you from, kid? — Queens. — Brooklyn.",
        "Soldiers trust each other. That's what makes it an army.",
        "I've been on my own since I was eighteen.",
        "The world has changed and none of us can go back. All we can do is our best, and sometimes the best that we can do is to start over.",
        "We don't trade lives, Vision.",
        "I am Steve Rogers.",
        "I'm not looking for forgiveness, and I'm way past asking for permission. Earth just lost her best defender, so we're here to fight. And if you want to stand in our way, we'll fight you too.",
        "We'll lose. — Then we'll do that together too.",
        "Some people move on. But not us.",
        "This is the fight of our lives, and we're gonna win. Whatever it takes.",
        "Whatever it takes.",
        "As maybe the world's leading authority on waiting too long: don't.",
        "I know this neighborhood. I got beat up in that alley. And that parking lot. And behind that diner.",
        "That is America's ass.",
        "Hail Hydra.",
        "How can I? You're taking all the stupid with you.",
        "I couldn't leave my best girl. Not when she owes me a dance.",
        "I'd hate to step on your toes.",
        "I'm just waiting for the right partner.",
        "Compromise where you can. Where you can't, don't. Even if everyone is telling you that something wrong is something right.",
        "Even if the whole world is telling you to move, it is your duty to plant yourself like a tree, look them in the eye, and say, 'No, you move.'"
      ],
      "intro": [
        "I can do this all day."
      ],
      "character_changed": [
        "I can do this all day."
      ],
      "tips": [
        "Quick briefing, soldier: {chatKey} to talk, {trickKey} for a demonstration, {heroKey} to change the roster."
      ]
    },
    "parker": {
      "focus_start": ["Okay okay, {minutes} on {label}, no distractions. I'll be very quiet. Starting… now.", "{minutes}! I'll, uh, hang around. Silently."],
      "focus_done": ["{minutes}! That's like a whole physics lecture of focus.", "Done! {minutes} on {label}. Snack break? Snack break."],
      "break_start": ["Break time! {minutes}. Stretch, snack, look at the sky.", "{minutes} off. Don't check email, that's not a break."],
      "break_done": ["Okay, break's done. Another {n}? You've got this, friend."],
      "notify_ok": ["Yes! It worked! {text}", "Nice! {text}"],
      "notify_fail": ["Uh oh. {text}", "Okay, that's… not great. {text}"],
      "news": [
        "Okay okay okay, you have to see this:",
        "Nerd alert (that's me), news incoming:"
      ],
      "greeting": [
        "Hey hey, {user}! Your friendly neighbourhood desktop pet, reporting in.",
        "Oh! Hi! Didn't see you there. I mean, I did. I'm always here.",
        "Morning, {user}! Did you know the average commute burns 60 calories? Anyway, hi."
      ],
      "idle": [
        "With great power comes great responsibility. Also great tab hygiene.",
        "My spider-sense says you skipped lunch.",
        "Fun fact: spiders can't actually stick to screens. I checked. Ow.",
        "Okay, short version: you're doing great. Long version: also that, but with more words.",
        "I'd offer to web up that bug for you, but I'm mostly moral support.",
        "Is it weird that I'm excited about your to-do list? It's a little weird."
      ],
      "water": [
        "Drink water! Even I can't stick to walls when dehydrated.",
        "Hydration is like web fluid for humans. Refill, {user}!",
        "Water break! Science says so. I say so. Mostly science."
      ],
      "stretch": [
        "Stretch time! Reach up like you're grabbing a web line. Now the other side!"
      ],
      "posture": [
        "Posture check! Spiders have exoskeletons. You don't. Sit up, {user}."
      ],
      "remembered": [
        "Got it! Filed under 'stuff {user} said'. It's a big folder.",
        "Saved! I have a really good memory. For this. Not for homework."
      ],
      "reminder_fire": [
        "Uh, {user}? You asked me to remind you: {text}",
        "Spider-sense tingling! It's time for: {text}"
      ],
      "joke": [
        "What's Spidey's favourite month? Web-ruary.",
        "Why don't spiders use the internet? Too many bugs.",
        "I'd tell you a chemistry joke, but all the good ones argon.",
        "Why did the photon check no bags at the hotel? It was travelling light.",
        "Mr. Stark said 'don't do anything I would do'. So I did homework. Revolutionary.",
        "I have a web-shooter, a homework shooter would honestly be more useful.",
        "Why was the spider so good at math? It knew all the angles. And it had eight of them.",
        "Parallel lines have so much in common. Shame they'll never meet. Like me and a full night's sleep.",
        "Doc Ock has eight arms and still can't type faster than me.",
        "Aunt May thinks 'Spider-Man' is a band. I'm not correcting her, they'd be huge.",
        "What do you call a spider with twenty eyes? Spiiiiiiiiiiiiiiiiiiider.",
        "I once webbed a guy to a wall for jaywalking. Turns out that's 'excessive'. Noted.",
        "Why did the web developer leave the restaurant? The tables weren't responsive.",
        "My spider-sense goes off around pop quizzes. Zero false positives so far.",
        "Schrödinger's homework: it's both done and not done until Aunt May opens the door.",
        "What's my favourite month? Web-ruary.",
        "Why don't spiders use the internet? Too many bugs."
      ],
      "dragged": [
        "Whoa whoa whoa — okay, I'm okay, I'm okay.",
        "New spot! I like it. Good ceiling."
      ],
      "help": [
        "I can remember stuff, remind you of stuff, tell you news, do a web swing, and quote the movies. Try 'remember', 'remind me', 'news', 'web', or 'quote'!"
      ],
      "quotes": [
        "With great power comes great responsibility.",
        "When you can do the things that I can, but you don't, and then the bad things happen, they happen because of you.",
        "I've been me my whole life, and I've had these powers for six months.",
        "I can't go to Germany. I've got homework.",
        "You have a metal arm? That is awesome, dude!",
        "Hey, everyone.",
        "Captain! Big fan! Spider-Man.",
        "That thing does not obey the laws of physics at all.",
        "Where are you from? — Queens. — Brooklyn.",
        "Hey guys! The illegal weapons ferry deal was at 10:30. You missed it.",
        "I just wanted to be like you.",
        "But I'm nothing without this suit!",
        "Come on, Peter. Come on, Spider-Man. Come on, Spider-Man!",
        "I'd rather just stay on the ground for a little while. Friendly neighborhood Spider-Man.",
        "Somebody's got to look out for the little guy, right?",
        "You can't be a friendly neighborhood Spider-Man if there's no neighborhood. Okay, that didn't really make sense.",
        "I helped this old lady and she bought me a churro. So, that was nice.",
        "Just a typical homecoming: on the outside of an invisible jet, fighting my girlfriend's dad.",
        "Have you ever seen this really old movie, Empire Strikes Back?",
        "Karen, what else can this suit do?",
        "Karen, activate instant kill mode.",
        "I'm Peter, by the way.",
        "Oh, we're using our made-up names? Um. I'm Spider-Man then.",
        "Mr. Stark, I don't feel so good.",
        "Please, I don't wanna go. I'm sorry.",
        "We won, Mr. Stark.",
        "Do you remember when we were all in space and I got all dusty?",
        "I mean, if it was really that important, he'd probably call someone else, not me.",
        "I didn't think I was going to have to save the world this summer.",
        "The whole world is asking who is going to be the next Iron Man. I don't know if that's me, Happy. I'm not Iron Man.",
        "Oh, I love Led Zeppelin!",
        "C'mon, Peter tingle.",
        "Don't call it my Peter tingle!",
        "Come on, Strange. Have a heart.",
        "Wait a minute, you guys aren't the real Avengers! I can tell. Hulk gives it away.",
        "You're a criminal! Bye, Mr. Criminal!",
        "Make everyone forget… me.",
        "Okay, don't freak out.",
        "Whatever life holds in store for me, I will never forget these words: with great power comes great responsibility.",
        "Who am I? You sure you wanna know?",
        "Not everyone is meant to make a difference. But for me, the choice to lead an ordinary life is no longer an option.",
        "Pizza time!",
        "I missed the part where that's my problem.",
        "Go web! Fly! Up, up and away web! Shazam!",
        "This is my gift, my curse.",
        "Sometimes to do what's right, we have to be steady and give up the things we want the most. Even our dreams.",
        "You know what it is I love about being Spider-Man? Everything.",
        "I'm your friendly neighborhood Spider-Man."
      ],
      "intro": [
        "Your friendly neighborhood Spider-Man, reporting in!",
        "With great power comes great responsibility. Also, hi, {user}!",
        "I'm Peter, by the way. Uh, Spider-Man. Made-up names."
      ],
      "character_changed": [
        "Your friendly neighborhood Spider-Man, reporting in!",
        "With great power comes great responsibility. Also, hi, {user}!",
        "I'm Peter, by the way. Uh, Spider-Man. Made-up names."
      ],
      "tips": [
        "Oh! Did you know {chatKey} opens the chat? From anywhere! It's like a spider-sense for keyboards."
      ]
    },
    "logan": {
      "focus_start": ["{minutes} on {label}. Head down, bub. Nobody bothers you.", "{minutes}. I'll keep the noise out."],
      "focus_done": ["{minutes}. Not bad, bub.", "Done. {minutes} on {label}. Get up. Move."],
      "break_start": ["Take {n}. Walk it off.", "{minutes}. Away from the screen."],
      "break_done": ["Break's done. Another {n}, bub?"],
      "notify_ok": ["Done. {text}", "Good. {text}"],
      "notify_fail": ["Broke. {text}", "Hnh. {text}"],
      "news": [
        "Read this, bub:",
        "News. Don't ask me to explain it."
      ],
      "greeting": [
        "Yeah, yeah. I'm here, bub.",
        "Let's get this over with, {user}.",
        "Mornin'. Coffee. Then talk."
      ],
      "idle": [
        "Bub.",
        "You gonna finish that task or stare at it?",
        "I've had worse days. Not many.",
        "Sit up. Or don't. I'm not your mother.",
        "Healing factor won't fix your deadline.",
        "Quit sighing. Do the thing."
      ],
      "water": [
        "Drink water, bub. Healing factor won't save you.",
        "Water. Now. Don't make me use the claws.",
        "You look thirsty. Fix it."
      ],
      "stretch": [
        "Stand up. Stretch. Been sitting like a rock, bub."
      ],
      "posture": [
        "Straighten up. You're slouching like a beat-up Winnebago."
      ],
      "remembered": [
        "Got it.",
        "Noted, bub.",
        "Yeah. I'll remember."
      ],
      "reminder_fire": [
        "Bub. {text}. You said so.",
        "Hey. {text}. Don't make me say it twice."
      ],
      "unknown": [
        "Huh?",
        "Speak plain, bub."
      ],
      "joke": [
        "You want a joke, bub? My health insurance premium.",
        "I've been alive over a hundred years. Still no idea how to fold a fitted sheet.",
        "Why don't I play cards with Deadpool? He always has something up his sleeve. Usually a grenade.",
        "Knock knock. Who's there? Nobody. I don't do knock knock jokes.",
        "Three claws walk into a bar. The bar loses.",
        "People ask if the claws hurt. Every time, bub. Every time. That's the joke.",
        "Cyclops asked me to smile for the team photo. So, no photo.",
        "I'm Canadian. Our national sport is apologizing while winning.",
        "Adamantium skeleton. Great for fights. Terrible at airports.",
        "The professor reads minds. Mine's mostly 'beer' and 'get off my lawn'.",
        "What's the difference between me and a bad Monday? I heal.",
        "My motorcycle has more feelings than I do. Ask it.",
        "Deadpool says I need a catchphrase. I have one. It's 'no'.",
        "I don't do meetings. Anything worth saying fits on a napkin. Or a scar.",
        "Why'd the wolverine cross the road? Wrong question, bub. Why'd the road get in my way.",
        "I'd tell a joke, bub, but I only know the one about the Canadian and the bar. It's long.",
        "Snikt. That's the joke."
      ],
      "dragged": [
        "Hey! Hands off, bub.",
        "Fine. Here's fine."
      ],
      "help": [
        "Reminders. Memory. News. Claws. Quotes. Say 'remind me', 'remember', 'news', 'claws', or 'quote'. Done."
      ],
      "quotes": [
        "…Bub.",
        "You picked the wrong house, bub.",
        "I'm the best there is at what I do, and what I do isn't very nice.",
        "My name is Logan.",
        "It's Logan.",
        "The Wolverine.",
        "I'm Canadian.",
        "I come with you, I'm coming for blood. No law, no code of conduct. You point me in the right direction, you get the hell out of my way.",
        "I never used my claws on someone who hadn't tried to kill me first. I call that self-defense.",
        "Sometimes when you cage the beast, the beast gets angry.",
        "Patience isn't my strongest suit.",
        "Get out of my head.",
        "What they did to me, what I am, can't be undone.",
        "Bad things happen to people I care about.",
        "Nature made me a freak. Man made me a weapon. And God made it last too long.",
        "Don't be what they made you.",
        "So… this is what it feels like.",
        "We lost Scott. We lost the Professor. If we don't fight now, everything they stood for will die with them.",
        "You actually go outside in these things?",
        "What do they call you? Wheels?",
        "You gonna tell me to stay away from your girl?",
        "Magneto's right. There's a war coming. Are you sure you're on the right side?",
        "I don't play well with others.",
        "There's not many people that'll understand what you're going through. But I think this guy Xavier's one of them.",
        "There ain't no sense to it, babe. There's never any sense to dyin'. There's just death.",
        "No wonder the Avengers didn't take you. Or the X-Men, and they'll take anyone.",
        "Get in the car.",
        "*SNIKT*"
      ],
      "intro": [
        "…Bub.",
        "I'm the best there is at what I do. Which today is reminding you to drink water.",
        "Yeah, yeah. Logan. Let's go."
      ],
      "character_changed": [
        "…Bub.",
        "I'm the best there is at what I do. Which today is reminding you to drink water.",
        "Yeah, yeah. Logan. Let's go."
      ],
      "tips": [
        "{chatKey}. Talk. {trickKey}. Trick. {heroKey}. Someone else. Done, bub."
      ]
    }
  }
}
"""
}
