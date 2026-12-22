extends RefCounted
## Cast at 16th & Mission. Resident lines are ordered: introduction, return, special replies.

const TEO_BUSY := "She's still out there. You can whistle, but she won't listen."
const TEO := {
	"Easy... easy... Luz, that's my eyebrow. You wanna fly her?\nE to test Luz":
		preload("res://assets/audio/mission/teo_meet.ogg"),
	"Go, Luz! Follow her to the mural! Headlands sells the grip suit.":
		preload("res://assets/audio/mission/teo_fly.ogg"),
	TEO_BUSY:
		preload("res://assets/audio/mission/teo_busy.ogg"),
}

const ALBA := {
	"Six flights up with soup. Then he tells me there's a lift.":
		preload("res://assets/audio/mission/alba_meet.ogg"),
	"See Cleo by the lift? She'll get you on the roof.":
		preload("res://assets/audio/mission/alba_back.ogg"),
}

const DEV := {
	"Lost my room last spring. Still got a whole wall on Sixteenth.":
		preload("res://assets/audio/mission/dev_meet.ogg"),
	"See the press by my mural? Three pulls and it's yours.":
		preload("res://assets/audio/mission/dev_back.ogg"),
}

const RUE := {
	"You see the forty-nine go by? I'm trying to make check-in.":
		preload("res://assets/audio/mission/rue_meet.ogg"),
	"Hang on. Hear that? Nah, that's the bass upstairs.":
		preload("res://assets/audio/mission/rue_back.ogg"),
}

const INEZ := {
	"Grip suit? Try the mural next door. Please, not my windows.":
		preload("res://assets/audio/mission/inez_meet.ogg"),
	"Those little handprints up there? My grandson.":
		preload("res://assets/audio/mission/inez_back.ogg"),
}

const CLEO := {
	"Going up? You're fine in those. Just watch the gap.\nE again for the roof":
		preload("res://assets/audio/mission/cleo_meet.ogg"),
	"Up you go!":
		preload("res://assets/audio/mission/cleo_back.ogg"),
}

const XAN := {
	"Hear that kick? That's the gate at Sixteenth Street BART.":
		preload("res://assets/audio/mission/xan_meet.ogg"),
	"Took me nine fares to get it clean.":
		preload("res://assets/audio/mission/xan_back.ogg"),
}

const BEA := {
	"We went to school with Xan. She'd record anything.":
		preload("res://assets/audio/mission/bea_meet.ogg"),
	"That's my locker slamming on her first record!":
		preload("res://assets/audio/mission/bea_back.ogg"),
}

const JULES := {
	"My first date was up here. No railing then.":
		preload("res://assets/audio/mission/jules_meet.ogg"),
	"Kept a good grip on him.":
		preload("res://assets/audio/mission/jules_back.ogg"),
}

const MAE := {
	"I brought headphones. You know, in case the DJ was bad.":
		preload("res://assets/audio/mission/mae_meet.ogg"),
	"Haven't needed 'em yet.":
		preload("res://assets/audio/mission/mae_back.ogg"),
}

const PAZ := {
	"Came up for a photo. That was three hours ago.":
		preload("res://assets/audio/mission/paz_meet.ogg"),
	"Still haven't taken it.":
		preload("res://assets/audio/mission/paz_back.ogg"),
}

const BEN := {
	"My watch thinks I'm running up Twin Peaks!":
		preload("res://assets/audio/mission/ben_meet.ogg"),
	"A mile and a half. Haven't moved an inch.":
		preload("res://assets/audio/mission/ben_back.ogg"),
}

const KAI := {
	"You know what my cab did? Dropped me on the wrong roof!":
		preload("res://assets/audio/mission/kai_meet.ogg"),
	"I had to walk down to come back up.":
		preload("res://assets/audio/mission/kai_back.ogg"),
}

const LOU := {
	"First time I've sat down since lunch.":
		preload("res://assets/audio/mission/lou_meet.ogg"),
	"If they want me to dance, they'll have to move the couch.":
		preload("res://assets/audio/mission/lou_back.ogg"),
}

const VIC := {
	"Watch Lou's foot. Says he hates this song.":
		preload("res://assets/audio/mission/vic_meet.ogg"),
	"Right on the beat, every time.":
		preload("res://assets/audio/mission/vic_back.ogg"),
}

const LIDIA_START := "Three colors. One pull each."
const LIDIA_MISS := "Let it come to you."
const LIDIA_HUNG := "Look at that! Your first print, up on Sixteenth."
const LIDIA_AGAIN := "One for the fridge?"
const LIDIA_REPRINT := "That's a clean edge. Now sign it."
const LIDIA := {
	LIDIA_START:
		preload("res://assets/audio/mission/lidia_start.ogg"),
	LIDIA_MISS:
		preload("res://assets/audio/mission/lidia_miss.ogg"),
	LIDIA_HUNG:
		preload("res://assets/audio/mission/lidia_hung.ogg"),
	LIDIA_AGAIN:
		preload("res://assets/audio/mission/lidia_again.ogg"),
	LIDIA_REPRINT:
		preload("res://assets/audio/mission/lidia_reprint.ogg"),
}
