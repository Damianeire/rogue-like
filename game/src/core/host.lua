-- Pell, the bard who follows you down. Reacts to game events with commentary.
-- Uses the game's flavour RNG so changing lines never changes gameplay for a seed.

local Themes = require("src.core.themes")

local Host = {}

Host.NAME = "Pell"

Host.lines = {
  intro = {
    "I'm Pell, your bard. You go down, I write it up. You were having a quiet pint until the tavern floor gave way.",
  },
  -- first floor of each region below the cellars (src/core/themes.lua)
  region_crypt = {
    "The Crypt. Everyone down here is very quiet. In a crowd, I find that suspicious.",
    "Floor {depth}, and the Crypt. Mind the bones. Some of them still have opinions.",
    "A crypt. Lovely acoustics. Terrible audience.",
  },
  region_fungal = {
    "The Fungal Caverns. Don't lick anything. I say that as a friend and a witness.",
    "Mushrooms that glow. In my experience, that's never the good kind.",
    "Floor {depth}. It smells like a damp cellar had ambitions.",
  },
  region_flooded = {
    "The Flooded Halls. Wet boots, wet lute, wet ballad. Marvellous.",
    "Floor {depth}: knee-deep and rising. I'll narrate from the stairs.",
    "Water everywhere. At least the blood rinses off.",
  },
  floor_start = {
    "Floor {depth}. The air smells of mildew and poor decisions.",
    "Floor {depth}. You've outlived the tavern's predictions. They're furious.",
    "Floor {depth}. I've started the verse. Please don't make it the last one.",
    "Floor {depth}. Somewhere down here, something just smelled you.",
    "Ah, Floor {depth}. The stonework is lovely. Shame about the residents.",
    "Floor {depth}. Fresh monsters, same hero. Barely.",
    "Floor {depth}. Mind the drop. Too late, I suppose.",
    "Floor {depth}. I'm told the view improves. I'm told a lot of things.",
    "Floor {depth}. Deeper than most heroes get. Shallower than most graves.",
    "Floor {depth}. Same darkness, new management.",
    "Floor {depth}. The walls are damp. So, I suspect, is your nerve.",
    "Floor {depth}. Let's call this the second act. Third, if you die quickly.",
    "Floor {depth}. I'd describe the smell, but this ballad has standards.",
    "Floor {depth}. Every step down is a verse up. That's my rate, anyway.",
    "Floor {depth}. A fine place for a heroic deed. Or a sit down.",
    "Floor {depth}. Still alive. The tavern is paying out with very bad grace.",
    "Floor {depth}. Quiet, isn't it? I hate it when it's quiet.",
    "Floor {depth}. Somewhere an old adventurer's ghost is sharpening a sword. Not yours. Yet.",
  },
  kill = {
    "Down goes the {monster}. That's a couplet at least.",
    "And the {monster} is no more. Its mother will be furious.",
    "Brutal. Efficient. Mildly unhygienic. Farewell, {monster}.",
    "That {monster} had a family. Not a nice one, but still.",
    "Ooh. Even I felt that one. So did the {monster}.",
    "Another {monster} for the ballad.",
    "The {monster} is finished. Rhymes with 'diminished'. I'm keeping it.",
    "Goodnight, {monster}. Nobody will write you a song. Except me, briefly.",
    "One fewer {monster}. The dungeon thanks you. Grudgingly.",
    "That's the {monster} sorted. Next verse.",
    "The {monster} has left the ballad.",
    "A clean kill. Well. A kill.",
    "Was that a {monster}? Past tense now.",
    "I'll give the {monster} a dignified exit. In the footnotes.",
    "Another {monster} for the pile. Lovely technique. Terrible smell.",
    "The {monster} never stood a chance. I'm rounding up.",
    "Farewell, {monster}. You were mostly teeth.",
    "Splendid. I've run out of words for 'dead', so I'm reusing 'dead'.",
  },
  crit = {
    "A mighty blow! I'm writing that one down twice.",
    "Oh, that's going on the tapestry.",
    "Critical! The ballad just gained a chorus.",
    "Now THAT rhymes with victory. Nearly.",
    "Oof. That one had some weight behind it.",
    "Right on the mark. The old sword-masters would weep.",
    "Crushing! I'm adding a key change.",
    "A blow for the ages. The ages may not want it.",
    "That's a hit. I mean the ballad, mostly.",
    "You hit it like you meant it, and you meant it.",
    "Glorious. Do that again where the crowd can see.",
    "Even the walls winced.",
  },
  low_hp = {
    "You're looking a bit translucent. Very dramatic. Keep it up.",
    "Low on health! I've pencilled in a tragic ending, just in case.",
    "The healers have been notified. The healers are in another kingdom.",
    "Tension! Peril! Blood loss! THIS is what sells ballads.",
    "You're leaking. Heroes don't leak. Stop it.",
    "Half the ballad is about you dying. I'd rather not write the other half.",
    "Maybe a potion? I ask as a friend. And as your biographer.",
    "Your health is low and my rhymes are getting darker.",
    "If you die now, the last verse is going to be very short.",
    "The red bits are supposed to stay inside.",
    "I've seen healthier corpses. Not many, but some.",
    "Drink something. Anything. Ideally red.",
  },
  level_up = {
    "Level up! Slightly harder to kill. I'll need longer words.",
    "Ding. Stronger, tougher, still unpaid.",
    "A new level! The odds have been adjusted. Not in your favour.",
    "Level up! Your legend grows. Your hat size, too.",
    "Stronger again. I'll have to stop calling you 'the lad'.",
    "Another level. The monsters will be informed.",
    "You've improved. Annoyingly, so have they.",
    "Level up! Somewhere, your old weapons master feels a chill.",
    "Look at you. Practically competent.",
  },
  box_open = {
    "A chest! Probably not a trap. Probably.",
    "Treasure! I'll describe it as 'a hoard'. Artistic licence.",
    "Ooh, what's inside? Not a refund.",
    "A chest. Wealth! Or moths. Let's see.",
    "Whoever owned that is either dead or about to be cross.",
    "Free loot. My favourite kind, after paid gigs.",
    "Chests down here are like drummers: you never know what you'll get.",
    "Treasure: the second-oldest reason for going underground.",
    "Pop it open. The ballad needs a shopping montage.",
  },
  timer_warn = {
    "Your torch is burning low. Fifty turns, then the dark gets ideas.",
    "Torch is guttering. Things down here like the dark. They like you less.",
    "Torch is dying. I'd hurry, but I'm not the one with legs.",
    "Fifty turns of light left. Then we see what's in the dark. Spoiler: teeth.",
    "Your torch is down to its last song. So to speak.",
    "Light's going. The stairs, perhaps? Just a thought.",
  },
  timer_out = {
    "Torch's out. Hear that skittering? That's company.",
    "Darkness! More monsters, fewer witnesses. Mostly just me.",
    "Pitch black. My favourite setting for a tragedy.",
    "No torch. You'll have to find the stairs by smell. Good luck.",
    "The dark's here. So are its friends.",
    "Lights out. I'll narrate by ear.",
  },
  idle = {
    "Standing still. Riveting. My audience is leaving.",
    "Is this a ballad or a still life? MOVE.",
    "I can't rhyme 'waiting'. Please stop waiting.",
    "I've seen statues with more get-up-and-go.",
    "This is the slow movement, is it?",
    "The crowd came for a delve, not a nap.",
    "Hello? Hero? The adventure is that way.",
    "Every turn you stand there, a ballad dies.",
    "Waiting for something? It's waiting for you, too. With teeth.",
  },
  descend = {
    "Down the stairs! Commitment. I like it.",
    "And down we go. Pack a lunch.",
    "Leaving so soon? The monsters here are devastated.",
    "Downward, ever downward. Like my career.",
    "Another floor down. You're making a habit of this.",
    "Down we go. I'll mind the echo.",
    "Stairs taken. The floor above will tell stories. Short ones.",
    "Lower and lower. The rent must be cheap down here.",
    "Descending! Mind your head. Mind everything, really.",
  },
  death = {
    "And so our hero fell. I'll make it sound braver than it was.",
    "Oh no. Oh no no no. Right, I'll need a sadder tune.",
    "Felled by a {killer}. I'll say it was a dragon.",
    "That's the end of the tale. Tip your bard on the way out.",
    "Well. I suppose that's the chorus done.",
    "Gone. I'll be selling this one as a tragedy.",
    "Killed by a {killer}. The ballad ends on a minor chord.",
    "You died. The tavern owes me money now. Small mercies.",
    "And the tale ends. Mostly. I may add a dragon.",
    "Down you go, for good this time. I'll keep the lute warm.",
    "Slain by a {killer}. I'll call it a heroic sacrifice. For whom, unclear.",
    "A fine death. Untidy, but fine.",
  },
  boss_seen = {
    "{intro}",
  },
  shrine = {
    "A shrine. Choose carefully. Gods keep receipts.",
    "Free gifts from strangers in a cave. What could possibly go wrong?",
    "A shrine! I'll wait here. Gods and bards don't mix.",
    "A god with a stall. Busy down here, isn't it?",
    "Kneel if you like. I'll stand over here, out of smiting range.",
    "Blessings on offer. Read the fine print. I'll wait.",
    "Gods, eh? Always giving. Always charging.",
    "Another shrine. The divine love a captive audience.",
    "Choose wisely. Or quickly. Quickly is also fine.",
  },
  blessed = {
    "Blessed! The small print is your problem.",
    "Divine favour. I'll put it in verse three, near the miracles.",
    "A blessing. Somewhere a god is writing your name in a ledger.",
    "Blessed! You glow slightly. It's a good look.",
    "Divine power. Bill to follow.",
    "A god owes you now. Or you owe a god. One of those.",
    "There's a holy shimmer about you. Or that's damp.",
    "Excellent. Now when you die, it'll be on purpose.",
    "Blessing received. I'll add harps.",
  },
  -- (and a word or two on each of the gods, more often than not)
  blessed_anvil = {
    "The Anvil Saint. Patron of being hit repeatedly. You'll get on.",
    "Skin like an anvil. Nobody ever saw an anvil dodge, mind.",
  },
  blessed_ember = {
    "The Ember Widow. Nobody asks what happened to the husbands.",
    "Kissed by the Ember Widow. That'll leave a mark on somebody.",
  },
  blessed_hound = {
    "The Laughing Hound. I've never been told what's funny. I worry.",
    "Good dog. Large dog. Larger teeth than I'd been led to expect.",
  },
  blessed_hungry = {
    "The Hungry Saint. Every kill a snack. Please don't tell me the details.",
    "Saint's Appetite. They'll all be awake for dinner. They are dinner.",
  },
  blessed_miser = {
    "The Old Miser gave you something. Check it. Then check your pockets.",
    "More treasure, more company. The Miser never gives, he invests.",
  },
  blessed_pilgrim = {
    "The Grey Pilgrim. Walked everywhere, arrived nowhere. My kind of god.",
    "Stamina of a pilgrim. Reflexes of one too, sadly.",
  },
  blessed_moth = {
    "The Moth Queen. Light on your feet, and oddly drawn to candles.",
    "Moth wings. Metaphorical, I hope. I'm not rhyming 'antennae'.",
  },
  blessed_bell = {
    "The Drowned Bell. It doesn't ring. That's rather the point of it.",
    "Hush, says the Bell. It costs you some fame. Nobody heard how.",
  },
  blessed_bramble = {
    "The Bramble Mother. No hugging from now on. Not that you were asked.",
    "You've gone prickly. Pricklier. I'll walk a bit further back.",
  },
  blessed_heron = {
    "The Patient Heron. Stand still. Stand still. Stand still. Stab.",
    "The Heron says the first blow counts. I say all of them do, but I'm only a bard.",
  },
  blessed_magpie = {
    "The Magpie Duchess. She likes you. Count your buttons.",
    "An eye for shiny things. She'll want to know where you left them, later.",
  },
  shrine_skip = {
    "Walking past free power. Bold. Unwise, but bold.",
    "Fine, keep your soul. I'm sure you'll find a use for it.",
    "Not today, gods. Very brave. Very rude.",
    "Walking past a god. I'll write that bit quietly.",
    "No blessing? Fine. More glory for the mortal.",
    "The gods will remember this. They have nothing else to do.",
  },
  omen = {
    "An omen. In my professional opinion, that's bad.",
    "Did you feel that? Verse twelve just got a minor key.",
    "Omens. The dungeon's way of saying 'try the stairs'.",
    "I've seen this before. Not in a good song.",
    "Something's changed. I can feel it in my lute.",
    "The dungeon's in a mood. Watch yourself.",
    "An omen! Usually followed by a funeral, but let's be optimistic.",
    "Signs and portents. My favourite. Very marketable.",
    "Ooh, foreboding. I'll do the next verse in a whisper.",
    "The stones are muttering again.",
    "That's an omen. I'd know. I've been one.",
    "Ominous. Write that down. Oh, wait. That's my job.",
  },
  omen_end = {
    "And it's gone. I'll tell the crowd you saw it off.",
    "Omen over. I've written it as a narrow escape.",
    "The omen passes. The dungeon goes back to its usual malice.",
    "All clear. Relatively.",
    "That's over. I'll tidy up the verse.",
    "The air settles. I didn't like it either.",
  },
  resume = {
    "Ah, you're back. I'd only got to verse nine.",
    "Where were we? Underground, in mortal danger. Lovely.",
    "Welcome back. The monsters kept your seat warm.",
    "Back already? I'd started a ballad about your retirement.",
    "Where were we? Ah yes: deep, dark, doomed.",
    "You're back! I'd started telling the goblins about you.",
    "Welcome back to the ballad. You missed nothing. I made sure.",
    "Ah. The hero returns. The monsters had relaxed.",
    "Back for more? Brave. Or forgetful.",
    "Picking up where we left off. In danger, as I recall.",
    "You've returned. I've tuned the lute twice.",
    "Right, then. Verse eleven, take two.",
  },
  merchant_seen = {
    "Mother Gannet, the pedlar. She takes payment in renown. Yours, ideally.",
    "Is that Mother Gannet? She sells to anyone who's anyone. Briefly, that's you.",
    "A pedlar, this deep? Mother Gannet goes where the desperate are. So, here.",
    "Mother Gannet's here. Hold on to your reputation.",
    "A pedlar in a dungeon. Either brave or very well armed.",
    "Mother Gannet. She once sold me my own lute.",
    "There's Mother Gannet. If she offers tea, decline.",
    "A shop! Down here! Commerce finds a way.",
    "Mother Gannet's set up shop. Business must be dead. Literally.",
  },
  -- vaults (src/core/vault.lua)
  vault_seen = {
    "A vault. Iron door, big lock. Nobody locks up rubbish. Well, my uncle did.",
    "Ooh, a locked door. Every good ballad has one. The bad ones never open it.",
    "Solid iron. Kicking it would make a fine comic verse, if you'd like to try.",
  },
  keeper_seen = {
    "That {monster} is wearing a key. I expect it's attached to it. Emotionally.",
    "Spot the {monster} with the key. Somebody trusted it with that. Somebody was wrong.",
    "A {monster} with a job title. Keeper of the keys. Not for long, I'd imagine.",
  },
  key_found = {
    "Finders keepers. The keeper's past objecting.",
    "One vault key, slightly bloody. Shall we see what it opens?",
    "You have the key. I have a good feeling. I've been wrong before.",
  },
  vault_open = {
    "Behold! Treasure, dust, and the smell of somebody else's savings.",
    "Open at last. Take everything. It's what they'd have wanted. It isn't.",
    "A vault, cracked. The ballad gets a heist verse. I do love a heist verse.",
  },
  vault_choice = {
    "One of three. You'll wonder about the other two for years.",
    "The {item}, then. I'd have gone for the other one. Any other one.",
    "Dust. Two perfectly good treasures, and now I'm sneezing.",
  },
  warden_wakes = {
    "It moved. The armour moved. There's nobody in the armour!",
    "Ah. That one wasn't decorative. It's slow, though. Hint. Hint.",
    "Somebody's inherited a grudge and no body to keep it in. Walk briskly.",
  },
  vault_missed = {
    "You've still got the vault key. The vault is back up there. A souvenir, then.",
    "Leaving with the key and without the treasure. Bold. Baffling, but bold.",
  },
  -- armouries (src/core/armoury.lua)
  armoury_seen = {
    "Crossed swords on the door. Either an armoury or a very aggressive pub.",
    "An armoury. Free swords, provided you can persuade the current owners.",
    "That's an armoury. You don't have to go in. I'd like you to, but you don't have to.",
  },
  armoury_enter = {
    "Good evening, gentlemen. Don't get up. Ah. They're getting up.",
    "In we go. I'll be just behind you. Well behind you.",
    "Stand in the doorway, that's my advice. They can only queue.",
  },
  armoury_dice = {
    "They're playing dice. Quietly, now. Pick the one who's winning.",
    "A guard room, a chest of winnings, and not one of them looking up. Lovely.",
    "Don't cough. Don't clank. Hit something.",
  },
  armoury_captain = {
    "That one has a medal. In my experience they're given for being hard to kill.",
    "A captain. Wide awake, shiny boots, no sense of humour.",
  },
  armoury_cleared = {
    "The guards are down. Help yourself. Mind the pointy end, it's all pointy end.",
    "A whole armoury, taken single-handed. That's not a verse, that's a chapter.",
    "Quiet at last. Try on a hat. Take two.",
  },
  -- the Thirsty Stone (src/core/altar.lua)
  altar_seen = {
    "A stone with a mouth. In my experience, never feed anything that's all mouth.",
    "Candles. Somebody keeps lighting those. I'd rather not know who.",
    "Ah. A Thirsty Stone. It's not after water.",
  },
  altar_gift = {
    "Blood for baubles. I've signed worse contracts.",
    "It likes you. Or it likes how you taste. Take the compliment.",
    "Fair trade. You'll grow more blood. Probably.",
  },
  altar_nothing = {
    "Robbed by a rock. I'll say it was a dragon.",
    "All that blood for a belch. We've all had dinners like it.",
    "Nothing. The house always wins, even when the house is a stone.",
  },
  altar_company = {
    "You've rung the dinner bell. You're also the dinner.",
    "Company! I'd offer you my seat, but I'm already leaving it.",
    "That's the trouble with feeding things. Others turn up.",
  },
  buy = {
    "Spent on credit of your name. I'll write you back up in the next verse.",
    "A fine purchase. Your fame is now slightly smaller and much better armed.",
    "She'll tell everyone she robbed you. She'll be right.",
    "Purchase made. I'll cut the verse where you were famous.",
    "Money well spent. Fame well spent, rather.",
    "Bought! A hero should look the part.",
    "Lovely. Your name's a bit lighter, your pack a bit heavier.",
    "She smiled at that sale. Never a good sign.",
    "That cost you some glory. Earn it back. Quickly.",
  },
  shop_poor = {
    "Turns out your name isn't worth that much yet. Go and do something heroic.",
    "Insufficient fame. Kill something impressive and come back.",
    "She wants renown, and you're a bit short. Of renown.",
  },
  -- context: the crowd thinning while you dawdle, a run of clean kills, an old enemy
  renown_low = {
    "The crowd's thinning. I'm down to my mum and a curious goblin.",
    "Nobody's watching. Do something dramatic, please.",
    "Your fame is fading. All this standing about doesn't sell ballads.",
    "We've lost the back rows. Time for a heroic act.",
  },
  untouched = {
    "Five down and not a scratch. Are you sure you're the hero I signed?",
    "Untouched! Either you're good, or they're terrible.",
    "Not a mark on you. I'll have to invent some peril.",
    "Flawless. Please don't ruin it.",
  },
  nemesis_seen = {
    "A {monster}. You two have history.",
    "Oh, a {monster}. Last time didn't go well. For you.",
    "A {monster}! Revenge, perhaps? Or a rerun.",
    "Careful. The {monster}s have your number.",
  },
  death_nemesis = {
    "The {killer} again. I'm calling it a rivalry. They're winning it.",
    "Killed by a {killer}. Again. The ballad has a recurring villain now.",
    "Another {killer} victory. I'm starting to root for them.",
  },
  spores = {
    "The {monster} goes off like a sneeze in a flour mill. Breathe shallow.",
    "Spores. Lovely. I'll be coughing out the chorus for a week.",
    "It burst. As mushrooms go, that was a very passive-aggressive death.",
    "Poisoned by a toadstool's last breath. The ballad will need a delicate rhyme.",
  },
  hooked = {
    "Reeled in by a {monster}. I'll put it in the ballad as a daring leap.",
    "You've been landed. Don't flop about, it only encourages them.",
    "Hauled in like a herring. The tavern would love this one.",
    "A boathook. In a dungeon. Someone down here has a sense of humour.",
  },
  collapse = {
    "Down it goes. Into a heap. A heap that is, I can't help noticing, still twitching.",
    "Skeletons. They never know when they're beaten. Smash the pile, would you?",
    "It fell apart. Don't turn your back on a pile of bones; they hold grudges.",
  },
  rise = {
    "It's up again. Some people can't take a hint.",
    "The {monster} reassembles itself. Bit of a knee on backwards, but it's keen.",
    "Back from the dead, and in a mood. I did say smash the pile.",
  },
  scattered = {
    "And stay down. Finally, a skeleton that listens.",
    "Bones everywhere. Someone else can sweep up.",
  },
  split = {
    "The {monster} has split in two. Twice the jelly, half the dignity.",
    "Now there are two of them. I'd call that a setback.",
    "Hit it again and there'll be a choir. Hit it harder, ideally.",
    "It's dividing. Mathematically impressive. Tactically awful.",
    "More {monster}. The ballad needs a counting verse now.",
  },
  stolen = {
    "That {monster} has your {item}. I'd give chase, but I'm a bard.",
    "Your {item}, gone. Mugged by something the size of a boot.",
    "The {monster} took your {item}. Bold. I'm putting it in the chorus.",
    "Robbed! By a {monster}! The ballad was going so well.",
    "A {monster} with your {item}. Throw something. Throw anything.",
  },
  thief_escaped = {
    "And it's away with your {item}. I'll list it under 'losses, minor, humiliating'.",
    "The {monster} got clean away. I'd have rhymed 'thief' with 'grief', but you look upset already.",
    "Gone, and your {item} with it. Next time, guard your pockets like they owe you money.",
  },
  recovered = {
    "Your {item}, recovered. Crime doesn't pay. It barely even jogs.",
    "And that's your {item} back. The {monster} should have kept running.",
    "Justice, swift and slightly grubby. Your {item} is back.",
  },
  -- the Flooded Halls
  ripples = {
    "Ripples, and there's no wind. I'd hit them. From here. Well, you would.",
    "That patch of water is watching you. Hit it before it introduces itself.",
    "Something's lying low over there. Literally. Go round, or go first.",
  },
  surface = {
    "Up she comes! I've had that exact nightmare about baths.",
    "A {monster}! In the puddle! The whole time!",
    "She only wanted your ankles. Then the rest of you.",
  },
  surface_struck = {
    "You hit the water and the water said a very rude word.",
    "Ambushed the ambush. That's going in the chorus.",
  },
  dive = {
    "Gone under. Watch the ripples, not the reflection.",
    "She's circling. I hate it when the scenery circles.",
  },
  charging = {
    "It's crackling. We're standing in water. Do the sum.",
    "The {monster} is about to share something with the group. Leave the group.",
    "Two steps back. Three, if you're fond of your eyebrows.",
  },
  -- the Kelpie, floor 18
  rears = {
    "It's rearing! Sideways! Sideways is the brave direction!",
    "When a horse brings its own tide, one steps aside.",
    "The river's standing up. I'd not be where it's looking.",
  },
  kelpie_surface = {
    "Up it comes! Eleven stone of horse and forty of pond.",
    "There it is! Behind you! Beside you! I'm not good at sides!",
  },
  kelpie_dive = {
    "A horse that size, gone in six inches of water. I hate magic.",
    "Under it goes. Find the ripples before they find you.",
  },
  kelpie_boss_phase = {
    "I think you've annoyed the river.",
    "It's lathered now. Mostly because it's water.",
  },
  kelpie_boss_kill = {
    "The Kelpie's down, and so's the tide. My boots thank you.",
    "You led a horse to water and beat it there. That's the verse.",
  },
  -- the Ferryman, floor 21
  winds_up = {
    "Watch his hands! Long grip, get in. Short grip, get out!",
    "Here comes the pole. Stand where it isn't. That's all the advice I have.",
    "He's winding up. If the floor is lit, the floor is wrong.",
  },
  ferryman_hooked = {
    "He's brought you alongside. That's what he does with boats.",
    "Hauled in by the Ferryman. He thinks you've booked.",
  },
  ferryman_boss_phase = {
    "I think he's stopped offering you the scenic route.",
    "He's cross. The river's very quiet about it.",
  },
  ferryman_boss_kill = {
    "The Ferryman's down. Who takes him across? I'm not asking twice.",
    "You owe him nothing now. He'd have wanted it in writing.",
  },
  -- the Toad King, floor 24
  crouches = {
    "He's crouching. I've seen that look on a landlord. Move!",
    "Up he goes. Be somewhere else when he comes down.",
    "Don't admire the jump. Admire it from over there.",
  },
  toad_king_boss_phase = {
    "He's gone a deeper green. I don't think that's a good green.",
    "His Majesty is displeased. Wetly.",
  },
  toad_king_boss_kill = {
    "The king is dead. I'm not hailing whoever's next.",
    "Regicide, in a pond. It'll sing better than it smells.",
  },
  -- the Washerwoman, floor 27
  breath = {
    "She's breathing in. Nobody needs that much breath for anything nice. Hide!",
    "Behind a stone! Any stone! I've picked mine.",
    "That's a big breath. Be somewhere she isn't looking.",
  },
  menhir_falls = {
    "That stone stood four thousand years. Then it met you.",
    "I'd find another stone. I'd find it now.",
  },
  washerwoman_boss_phase = {
    "She's found a stain she doesn't like. I think it's you.",
    "She's rolled up her sleeves. Forearms like a blacksmith.",
  },
  washerwoman_boss_kill = {
    "She's hung up her washing for good. Is that... that is your shirt.",
    "The Washerwoman's done. Check the collar for your name. Actually, don't.",
  },
  shock_kill = {
    "The {monster}, felled by its own side. I'll call it weather.",
    "That's the {monster} cooked, and you never lifted a finger.",
  },
  -- status effects ("status" events become hero_<id> or monster_<id>; see Host.onEvent)
  hero_poison = {
    "Poisoned. On the bright side, I've always wanted a tragic verse.",
    "That sting will smart. A Healing Potion would sort it. I'm only saying.",
    "Venom. Very traditional. Drink something red.",
    "You've gone a fetching shade of green.",
  },
  hero_burning = {
    "You're on fire. I'd hoped that would stay figurative.",
    "The smell of roast hero. The ballad will call it incense.",
    "Burning. It'll pass. Most things do, one way or another.",
  },
  hero_stun = {
    "Seeing stars? Count them. It passes the time.",
    "That rang a bell. Several, by the sound of it.",
    "Steady. The room only looks like it's spinning.",
  },
  monster_burning = {
    "The {monster} is on fire. I'd call that a warm reception.",
    "Burn, {monster}. Slowly, for the ballad's sake.",
  },
  monster_stun = {
    "The {monster} is stunned. Hit it again while it's counting birds.",
    "Clonk. The {monster} has forgotten what year it is.",
    "That's the {monster} seeing stars. Make them shooting stars.",
  },
  status_kill = {
    "The {monster}, burnt to a crisp. Well done. Very well done.",
    "Cooked through. The {monster} won't be needing seconds.",
    "The {monster} went out in a blaze. Not of glory. Just a blaze.",
  },
  -- traps (a "trap" event becomes trap_<id>; see Host.onEvent)
  trap_spikes = {
    "Spikes. In the floor. Who builds these places?",
    "Ow, on your behalf. Watch where you put your feet. All of them.",
    "A spike plate. I'll write it as a daring leap. You'll know.",
  },
  trap_alarm = {
    "Well, that's everyone up. Breakfast is you.",
    "A bell. Lovely tone. Terrible timing.",
    "You've rung for service. The whole floor is coming.",
  },
  trap_trapdoor = {
    "Down you go! Shortcut or catastrophe, we'll find out together.",
    "Mind the... ah. Never mind. Mind the landing.",
    "The floor's opinion of you has finally given way.",
  },
  trap_jump = {
    "Through the trapdoor on purpose. Bold. Also slightly unhinged.",
    "Taking the express route. The stairs will be hurt.",
  },
  trap_spotted = {
    "Sharp eyes. That would have hurt.",
    "Good spot. I'd have stepped right on it. Well, you would have.",
    "A trap, found. The dungeon's sulking.",
  },
  throw = {
    "Throwing things in a dungeon. In my experience they come back less often than you'd hope.",
    "Nice arm. The {monster} will be writing a strongly worded letter.",
    "Throwing things at the {monster}. Very grown up. Very effective.",
    "From a safe distance. The ballad will say 'from point blank'.",
    "Lobbed at the {monster}. I'll describe the technique as 'heroic'.",
    "Something sharp, airborne, aimed at the {monster}. The classics endure.",
  },
  throw_kill = {
    "The {monster} never saw it coming. Well, it saw it coming. Briefly.",
    "Killed at range. The {monster} didn't even get to make its speech.",
    "One throw, one {monster}. I'm rounding that up to legendary.",
    "That's what I call a closing argument. Goodbye, {monster}.",
    "Felled from across the room. The {monster} feels cheated, posthumously.",
  },
  -- floor 15 (Entities.final): arriving, his change of mood, and the end
  finale = {
    "Floor 15. Can you smell stale ale? This far down? Oh. Oh no.",
    "Floor 15. There's a bar down here. Who puts a bar at the bottom of a dungeon?",
  },
  boss_phase = {
    "He's changed his mind about you. Not for the better.",
    "I've seen men barred for less. Keep hitting him.",
  },
  smash = {
    "Straight through his own table. He'll be putting that on your bill.",
    "Mind the furniture! He did not mind the furniture.",
    "That was good oak. He's picking bits of it out of his apron. Hit him.",
  },
  drift_seen = {
    "That cloud is moving. On its own. I'd let it have the room.",
    "Spores, adrift. Hold your breath, or hold a lit flask. Preferably from over there.",
    "A wandering cloud. It's slower than you. Most things that glow are.",
  },
  drift_burns = {
    "Whoomph. That's the technical term.",
    "You set fire to the air. I didn't know that was allowed.",
    "There goes the cloud. And both of my eyebrows.",
  },
  victory = {
    "It's done. The hero wins. I had a sad ending written and everything.",
    "You beat him. All that way down, over one pint. I'm not crying. It's the dust.",
    "That's the last verse. It rhymes, it scans, and you're alive. I'm astonished.",
  },
  retired = {
    "Home, then. Drinks are on the house. The house is ours now.",
    "And the hero went home. Nobody ever writes that one. I shall.",
  },
  delve_on = {
    "Further down? I'll need a second volume. And a second bard.",
    "You won. You can stop. You're not stopping. Right. Volume two.",
  },
  boss_kill = {
    "The {monster} falls! That's the third verse sorted.",
    "The {monster} is done for. I'm rhyming it with 'glorious'. Somehow.",
    "A boss, slain! The stairs are open and my quill is on fire.",
    "The {monster} is beaten. I'll need a bigger page.",
    "Down goes the {monster}! That's this floor's finale, at least.",
    "You beat the {monster}. I'll leave out the bit where you nearly didn't.",
    "The {monster} falls and the bars lift. I'm almost proud.",
    "The {monster}, defeated. Crowd goes mild.",
    "Hero thumps {monster}. I'll polish the headline later.",
  },
}

-- probability that an event gets a comment
Host.chance = {
  intro = 1, floor_start = 1, kill = 0.3, crit = 0.6, low_hp = 1, level_up = 1,
  box_open = 0.7, timer_warn = 1, timer_out = 1, idle = 1, descend = 0.5, death = 1,
  boss_seen = 1, boss_kill = 1, resume = 1, shrine = 1, blessed = 1, shrine_skip = 1,
  omen = 1, omen_end = 0.6, merchant_seen = 1, buy = 0.6, shop_poor = 1,
  renown_low = 1, untouched = 1, nemesis_seen = 1, throw = 0.15, throw_kill = 0.6,
  stolen = 1, thief_escaped = 1, recovered = 1, split = 0.35, spores = 0.5, collapse = 0.5, rise = 1, hooked = 0.5, scattered = 0.4,
  hero_poison = 0.6, hero_burning = 0.6, hero_stun = 0.5, monster_burning = 0.3, monster_stun = 0.4,
  ripples = 0.7, surface = 0.6, surface_struck = 0.5, dive = 0.4, charging = 0.5, shock_kill = 1,
  rears = 0.5, kelpie_surface = 0.7, kelpie_dive = 0.7, kelpie_boss_phase = 1, kelpie_boss_kill = 1,
  breath = 0.5, menhir_falls = 0.8, washerwoman_boss_phase = 1, washerwoman_boss_kill = 1,
  crouches = 0.4, toad_king_boss_phase = 1, toad_king_boss_kill = 1,
  winds_up = 0.4, ferryman_hooked = 0.6, ferryman_boss_phase = 1, ferryman_boss_kill = 1,
  boss_phase = 1, smash = 1, drift_seen = 1, drift_burns = 1, victory = 1, retired = 1, delve_on = 1,
  altar_seen = 1, altar_gift = 0.7, altar_nothing = 1, altar_company = 1,
  armoury_seen = 1, armoury_enter = 1, armoury_dice = 1, armoury_captain = 1, armoury_cleared = 1,
  vault_seen = 1, keeper_seen = 1, key_found = 0.6, vault_open = 1, vault_choice = 1, warden_wakes = 1, vault_missed = 1,
  status_kill = 0.6, trap_spikes = 0.7, trap_alarm = 1, trap_trapdoor = 1, trap_jump = 1, trap_spotted = 0.4,
}

-- these ignore the cooldown between comments
Host.priority = { intro = true, floor_start = true, low_hp = true, level_up = true, timer_out = true, death = true,
  boss_seen = true, boss_kill = true, resume = true, shrine = true, blessed = true, shrine_skip = true,
  omen = true, merchant_seen = true, nemesis_seen = true, stolen = true, thief_escaped = true,
  trap_alarm = true, trap_trapdoor = true, vault_open = true, vault_missed = true, vault_choice = true, warden_wakes = true,
  armoury_enter = true, armoury_dice = true, armoury_captain = true, armoury_cleared = true,
  altar_nothing = true, altar_company = true, boss_phase = true, smash = true, drift_seen = true, drift_burns = true, victory = true, retired = true, delve_on = true,
  kelpie_boss_phase = true, kelpie_boss_kill = true, ferryman_boss_phase = true, ferryman_boss_kill = true,
  toad_king_boss_phase = true, toad_king_boss_kill = true,
  washerwoman_boss_phase = true, washerwoman_boss_kill = true }

Host.COOLDOWN = 5

local function fill(text, game, data)
  return (text:gsub("{(%w+)}", function(key)
    if key == "depth" then return tostring(game.depth) end
    if key == "monster" and data.monster then return data.monster.name end
    if key == "killer" and data.killer then return data.killer.name end
    if key == "item" and data.item then return data.item.name end
    if key == "viewers" then return tostring(game.viewers) end
    if key == "intro" and data.monster and data.monster.def.intro then return data.monster.def.intro end
    return "{" .. key .. "}"
  end))
end

function Host.onEvent(game, name, data)
  -- a status effect landing: Pell's take depends on what it was, and on whom
  if name == "status" and data and data.id then
    name = (data.hero and "hero_" or "monster_") .. data.id
  elseif name == "trap" and data and data.id then
    name = data.jumped and "trap_jump" or ("trap_" .. data.id)
  end
  if name == "surface" and data and data.struck then name = "surface_struck" end
  if name == "armoury_enter" and data and data.kind and Host.lines["armoury_" .. data.kind] then name = "armoury_" .. data.kind end
  -- some have lines of their own for what others do too
  local own = data and data.monster and data.monster.def and data.monster.def.id .. "_" .. name
  if own and Host.lines[own] then name = own end
  if name == "altar_drink" and data then
    name = (data.id == "nothing" or data.id == "company") and ("altar_" .. data.id) or "altar_gift"
  end
  if name == "boss_kill" and data.monster.def.final then return end   -- (the victory has its own lines)
  local lines = Host.lines[name]
  if not lines then return end
  -- the first floor of a new region gets a remark about the place instead
  if name == "floor_start" and Themes.entering(game.depth) then
    lines = Host.lines["region_" .. Themes.forDepth(game.depth).id] or lines
  end
  if name == "floor_start" and game.boss and game.boss.def.final then lines = Host.lines.finale end
  if name == "floor_start" and game.depth == 1 then
    -- the first words depend on who fell (src/core/backgrounds.lua)
    local bg = game.Backgrounds and game.Backgrounds.get(game.background)
    lines = (bg and bg.intro) and { bg.intro } or Host.lines.intro
  end
  -- killed by something that has killed you before: a rivalry
  if name == "death" and data and data.killer and game.nemeses and game.nemeses[data.killer.name] then
    lines = Host.lines.death_nemesis
  end
  -- a blessing: usually a word about the god who gave it
  if name == "blessed" and data and data.id and Host.lines["blessed_" .. data.id] and game.flavor:chance(0.75) then
    lines = Host.lines["blessed_" .. data.id]
  end
  if not Host.priority[name] and game.turn < (game.hostQuietUntil or 0) then return end
  if not game.flavor:chance(Host.chance[name] or 1) then return end
  local line = fill(game.flavor:pick(lines), game, data or {})
  -- "a Imp" -> "an Imp" (names are capitalised; Pell's own words never put "a" before one)
  line = line:gsub("^A ([AEIOU])", "An %1"):gsub("([%s%p])a ([AEIOU])", "%1an %2")
  game:message(Host.NAME .. ": " .. line, "host")
  game.hostQuietUntil = game.turn + Host.COOLDOWN
end

return Host
