extends RefCounted
## Cast by the original profile, not the random display name a walker gets on spawn.

const CAST := {
	"Jo": {
		"Mina knows every band that played here.": preload("res://assets/audio/city/jo_meet.ogg"),
		"Ask Mina about the blackout show.": preload("res://assets/audio/city/jo_back.ogg"),
		"I taped it on a borrowed deck. Didn't think anyone kept a copy.": preload("res://assets/audio/city/jo_deck.ogg"),
		"Ask Mina for Xan's encore. Tell her Jo sent you.": preload("res://assets/audio/city/jo_luna.ogg"),
		"Ask Mina about the blackout show. Say Jo sent you.": preload("res://assets/audio/city/jo_blackout.ogg"),
		"You know this song?": preload("res://assets/audio/city/jo_song.ogg"),
		"Leave Mina alone!": preload("res://assets/audio/city/jo_protect.ogg"),
		"Oh, hey again!": preload("res://assets/audio/city/jo_again.ogg"),
		"Give me a little room, please.": preload("res://assets/audio/city/jo_room.ogg"),
		"What was that?": preload("res://assets/audio/city/jo_noise.ogg"),
		"Watch out!": preload("res://assets/audio/city/jo_flee.ogg"),
		"I saw you take that. Put it back.": preload("res://assets/audio/city/jo_stolen.ogg"),
		"I saw what you did. Keep your distance.": preload("res://assets/audio/city/jo_violent.ogg"),
		"What happened back there? Is everyone okay?": preload("res://assets/audio/city/jo_safe.ogg"),
		"Put that back!": preload("res://assets/audio/city/jo_theft.ogg"),
		"Hey! Break it up!": preload("res://assets/audio/city/jo_warn.ogg"),
		"Back off!": preload("res://assets/audio/city/jo_backoff.ogg"),
		"You still up for coffee?": preload("res://assets/audio/city/jo_coffee.ogg"),
		"Yeah, give me a minute.": preload("res://assets/audio/city/jo_minute.ogg"),
		"Did you catch the last ferry?": preload("res://assets/audio/city/jo_ferry.ogg"),
		"No, I walked home.": preload("res://assets/audio/city/jo_home.ogg"),
	},
	"Mina": {
		"I come for the music. Jo comes for the view.": preload("res://assets/audio/city/mina_meet.ogg"),
		"Jo's still here. Must be a good view.": preload("res://assets/audio/city/mina_back.ogg"),
		"Jo taped our last gig. Go ask about it.": preload("res://assets/audio/city/mina_ask.ogg"),
		"Xan played this till the last train. We walked home.": preload("res://assets/audio/city/mina_train.ogg"),
		"We ran those keys off a cab battery till sunrise.": preload("res://assets/audio/city/mina_keys.ogg"),
		"Play Last BART on the jukebox to send it upstairs.": preload("res://assets/audio/city/mina_luna.ogg"),
		"I cued the blackout tape. Hit the jukebox on the right.": preload("res://assets/audio/city/mina_blackout.ogg"),
		"Yeah, they played it here last week.": preload("res://assets/audio/city/mina_song.ogg"),
		"Leave Jo alone!": preload("res://assets/audio/city/mina_protect.ogg"),
		"Oh, hey again!": preload("res://assets/audio/city/mina_again.ogg"),
		"Give me a little room, please.": preload("res://assets/audio/city/mina_room.ogg"),
		"What was that?": preload("res://assets/audio/city/mina_noise.ogg"),
		"Watch out!": preload("res://assets/audio/city/mina_flee.ogg"),
		"I saw you take that. Put it back.": preload("res://assets/audio/city/mina_stolen.ogg"),
		"I saw what you did. Keep your distance.": preload("res://assets/audio/city/mina_violent.ogg"),
		"What happened back there? Is everyone okay?": preload("res://assets/audio/city/mina_safe.ogg"),
		"Put that back!": preload("res://assets/audio/city/mina_theft.ogg"),
		"Hey! Break it up!": preload("res://assets/audio/city/mina_warn.ogg"),
		"Back off!": preload("res://assets/audio/city/mina_backoff.ogg"),
		"You still up for coffee?": preload("res://assets/audio/city/mina_coffee.ogg"),
		"Yeah, give me a minute.": preload("res://assets/audio/city/mina_minute.ogg"),
		"Did you catch the last ferry?": preload("res://assets/audio/city/mina_ferry.ogg"),
		"No, I walked home.": preload("res://assets/audio/city/mina_home.ogg"),
	},
	"Sal": {
		"Welcome in. Grab a spot at the rail.": preload("res://assets/audio/city/sal_meet.ogg"),
		"Back already? How's the night going?": preload("res://assets/audio/city/sal_back.ogg"),
		"Jo's got the story behind that jukebox.": preload("res://assets/audio/city/sal_story.ogg"),
		"Out of my bar. Now!": preload("res://assets/audio/city/sal_warn.ogg"),
		"Oh, hey again!": preload("res://assets/audio/city/sal_again.ogg"),
		"Give me a little room, please.": preload("res://assets/audio/city/sal_room.ogg"),
		"What was that?": preload("res://assets/audio/city/sal_noise.ogg"),
		"Watch out!": preload("res://assets/audio/city/sal_flee.ogg"),
		"I saw you take that. Put it back.": preload("res://assets/audio/city/sal_stolen.ogg"),
		"I saw what you did. Keep your distance.": preload("res://assets/audio/city/sal_violent.ogg"),
		"What happened back there? Is everyone okay?": preload("res://assets/audio/city/sal_safe.ogg"),
		"You still up for coffee?": preload("res://assets/audio/city/sal_coffee.ogg"),
		"Yeah, give me a minute.": preload("res://assets/audio/city/sal_minute.ogg"),
		"Did you catch the last ferry?": preload("res://assets/audio/city/sal_ferry.ogg"),
		"No, I walked home.": preload("res://assets/audio/city/sal_home.ogg"),
		"Put that back!": preload("res://assets/audio/city/sal_local_theft.ogg"),
		"Hey! Break it up!": preload("res://assets/audio/city/sal_local_warn.ogg"),
		"Back off!": preload("res://assets/audio/city/sal_local_backoff.ogg"),
	},
	"Ren": {
		"Sorry, just trying to unwind after work.": preload("res://assets/audio/city/ren_meet.ogg"),
		"Can we talk later?": preload("res://assets/audio/city/ren_back.ogg"),
		"Okay, one more song. Then I really have to go.": preload("res://assets/audio/city/ren_encore.ogg"),
		"Oh, hey again!": preload("res://assets/audio/city/ren_again.ogg"),
		"Give me a little room, please.": preload("res://assets/audio/city/ren_room.ogg"),
		"What was that?": preload("res://assets/audio/city/ren_noise.ogg"),
		"Watch out!": preload("res://assets/audio/city/ren_flee.ogg"),
		"I saw you take that. Put it back.": preload("res://assets/audio/city/ren_stolen.ogg"),
		"I saw what you did. Keep your distance.": preload("res://assets/audio/city/ren_violent.ogg"),
		"What happened back there? Is everyone okay?": preload("res://assets/audio/city/ren_safe.ogg"),
		"You still up for coffee?": preload("res://assets/audio/city/ren_coffee.ogg"),
		"Yeah, give me a minute.": preload("res://assets/audio/city/ren_minute.ogg"),
		"Did you catch the last ferry?": preload("res://assets/audio/city/ren_ferry.ogg"),
		"No, I walked home.": preload("res://assets/audio/city/ren_home.ogg"),
		"Put that back!": preload("res://assets/audio/city/ren_local_theft.ogg"),
		"Hey! Break it up!": preload("res://assets/audio/city/ren_local_warn.ogg"),
		"Back off!": preload("res://assets/audio/city/ren_local_backoff.ogg"),
	},
	"Val": {
		"Heading out to the launches? We've got fins.": preload("res://assets/audio/city/val_meet.ogg"),
		"How's the water?": preload("res://assets/audio/city/val_back.ogg"),
	},
	"June": {
		"I sleep near the pier. Best sunrise in town.": preload("res://assets/audio/city/june_meet.ogg"),
		"Still looking for that sunrise?": preload("res://assets/audio/city/june_back.ogg"),
		"Oh, hey again!": preload("res://assets/audio/city/june_again.ogg"),
		"Give me a little room, please.": preload("res://assets/audio/city/june_room.ogg"),
		"What was that?": preload("res://assets/audio/city/june_noise.ogg"),
		"Watch out!": preload("res://assets/audio/city/june_flee.ogg"),
		"I saw you take that. Put it back.": preload("res://assets/audio/city/june_stolen.ogg"),
		"I saw what you did. Keep your distance.": preload("res://assets/audio/city/june_violent.ogg"),
		"What happened back there? Is everyone okay?": preload("res://assets/audio/city/june_safe.ogg"),
		"Put that back!": preload("res://assets/audio/city/june_theft.ogg"),
		"Hey! Break it up!": preload("res://assets/audio/city/june_warn.ogg"),
		"You still up for coffee?": preload("res://assets/audio/city/june_coffee.ogg"),
		"Yeah, give me a minute.": preload("res://assets/audio/city/june_minute.ogg"),
		"Did you catch the last ferry?": preload("res://assets/audio/city/june_ferry.ogg"),
		"No, I walked home.": preload("res://assets/audio/city/june_home.ogg"),
		"Back off!": preload("res://assets/audio/city/june_local_backoff.ogg"),
	},
	"Kit": {
		"No, wait. Did you hear my cart? I keep my whole camp on it.": preload("res://assets/audio/city/kit_meet.ogg"),
		"There! Oh. Just another trolley.": preload("res://assets/audio/city/kit_back.ogg"),
		"Oh, hey again!": preload("res://assets/audio/city/kit_again.ogg"),
		"Give me a little room, please.": preload("res://assets/audio/city/kit_room.ogg"),
		"What was that?": preload("res://assets/audio/city/kit_noise.ogg"),
		"Watch out!": preload("res://assets/audio/city/kit_flee.ogg"),
		"I saw you take that. Put it back.": preload("res://assets/audio/city/kit_stolen.ogg"),
		"I saw what you did. Keep your distance.": preload("res://assets/audio/city/kit_violent.ogg"),
		"What happened back there? Is everyone okay?": preload("res://assets/audio/city/kit_safe.ogg"),
		"Put that back!": preload("res://assets/audio/city/kit_theft.ogg"),
		"Hey! Break it up!": preload("res://assets/audio/city/kit_warn.ogg"),
		"Back off!": preload("res://assets/audio/city/kit_backoff.ogg"),
		"You still up for coffee?": preload("res://assets/audio/city/kit_coffee.ogg"),
		"Yeah, give me a minute.": preload("res://assets/audio/city/kit_minute.ogg"),
		"Did you catch the last ferry?": preload("res://assets/audio/city/kit_ferry.ogg"),
		"No, I walked home.": preload("res://assets/audio/city/kit_home.ogg"),
	},
	"Vera": {
		"Lost my apartment. Still got my chess board. You play?": preload("res://assets/audio/city/vera_meet.ogg"),
		"Next game, you take white.": preload("res://assets/audio/city/vera_back.ogg"),
		"Oh, hey again!": preload("res://assets/audio/city/vera_again.ogg"),
		"Give me a little room, please.": preload("res://assets/audio/city/vera_room.ogg"),
		"What was that?": preload("res://assets/audio/city/vera_noise.ogg"),
		"Watch out!": preload("res://assets/audio/city/vera_flee.ogg"),
		"I saw you take that. Put it back.": preload("res://assets/audio/city/vera_stolen.ogg"),
		"I saw what you did. Keep your distance.": preload("res://assets/audio/city/vera_violent.ogg"),
		"What happened back there? Is everyone okay?": preload("res://assets/audio/city/vera_safe.ogg"),
		"Put that back!": preload("res://assets/audio/city/vera_theft.ogg"),
		"Hey! Break it up!": preload("res://assets/audio/city/vera_warn.ogg"),
		"Back off!": preload("res://assets/audio/city/vera_backoff.ogg"),
		"You still up for coffee?": preload("res://assets/audio/city/vera_coffee.ogg"),
		"Yeah, give me a minute.": preload("res://assets/audio/city/vera_minute.ogg"),
		"Did you catch the last ferry?": preload("res://assets/audio/city/vera_ferry.ogg"),
		"No, I walked home.": preload("res://assets/audio/city/vera_home.ogg"),
	},
	"Dez": {
		"Did the F just go by? I'm late again.": preload("res://assets/audio/city/dez_meet.ogg"),
		"No time, sorry!": preload("res://assets/audio/city/dez_back.ogg"),
		"Oh, hey again!": preload("res://assets/audio/city/dez_again.ogg"),
		"Give me a little room, please.": preload("res://assets/audio/city/dez_room.ogg"),
		"What was that?": preload("res://assets/audio/city/dez_noise.ogg"),
		"Watch out!": preload("res://assets/audio/city/dez_flee.ogg"),
		"I saw you take that. Put it back.": preload("res://assets/audio/city/dez_stolen.ogg"),
		"I saw what you did. Keep your distance.": preload("res://assets/audio/city/dez_violent.ogg"),
		"What happened back there? Is everyone okay?": preload("res://assets/audio/city/dez_safe.ogg"),
		"Put that back!": preload("res://assets/audio/city/dez_theft.ogg"),
		"Hey! Break it up!": preload("res://assets/audio/city/dez_warn.ogg"),
		"Back off!": preload("res://assets/audio/city/dez_backoff.ogg"),
		"You still up for coffee?": preload("res://assets/audio/city/dez_coffee.ogg"),
		"Yeah, give me a minute.": preload("res://assets/audio/city/dez_minute.ogg"),
		"Did you catch the last ferry?": preload("res://assets/audio/city/dez_ferry.ogg"),
		"No, I walked home.": preload("res://assets/audio/city/dez_home.ogg"),
	},
	"Lee": {
		"Watch the rails. They're slick when it rains.": preload("res://assets/audio/city/lee_meet.ogg"),
		"Keep your wheels off those tracks.": preload("res://assets/audio/city/lee_back.ogg"),
		"Oh, hey again!": preload("res://assets/audio/city/lee_again.ogg"),
		"Give me a little room, please.": preload("res://assets/audio/city/lee_room.ogg"),
		"What was that?": preload("res://assets/audio/city/lee_noise.ogg"),
		"Watch out!": preload("res://assets/audio/city/lee_flee.ogg"),
		"I saw you take that. Put it back.": preload("res://assets/audio/city/lee_stolen.ogg"),
		"I saw what you did. Keep your distance.": preload("res://assets/audio/city/lee_violent.ogg"),
		"What happened back there? Is everyone okay?": preload("res://assets/audio/city/lee_safe.ogg"),
		"You still up for coffee?": preload("res://assets/audio/city/lee_coffee.ogg"),
		"Yeah, give me a minute.": preload("res://assets/audio/city/lee_minute.ogg"),
		"Did you catch the last ferry?": preload("res://assets/audio/city/lee_ferry.ogg"),
		"No, I walked home.": preload("res://assets/audio/city/lee_home.ogg"),
		"Put that back!": preload("res://assets/audio/city/lee_local_theft.ogg"),
		"Hey! Break it up!": preload("res://assets/audio/city/lee_local_warn.ogg"),
		"Back off!": preload("res://assets/audio/city/lee_local_backoff.ogg"),
	},
}

const WALKERS := {
	"June": {
		"walk": {
			"I can hear the foghorns from my kitchen.": preload("res://assets/audio/city/june_walk.ogg"),
			"My kettle sings the harmony.": preload("res://assets/audio/city/june_walk_back.ogg"),
		},
		"errand": {
			"Look up. See that little bit of blue?": preload("res://assets/audio/city/june_errand.ogg"),
			"That's our summer. Hope you caught it.": preload("res://assets/audio/city/june_errand_back.ogg"),
		},
		"door": {
			"We haven't seen each other in six years.": preload("res://assets/audio/city/june_door.ogg"),
			"Picked up right in the middle of a sentence.": preload("res://assets/audio/city/june_door_back.ogg"),
		},
		"dog": {
			"She stops at every bakery.": preload("res://assets/audio/city/june_dog.ogg"),
			"I'm not complaining.": preload("res://assets/audio/city/june_dog_back.ogg"),
		},
	},
	"Kit": {
		"walk": {
			"My bus is two blocks away. Think I'll make it?": preload("res://assets/audio/city/kit_walk.ogg"),
			"Oh, good. It's stuck at the light.": preload("res://assets/audio/city/kit_walk_back.ogg"),
		},
		"errand": {
			"My brother just got into State!": preload("res://assets/audio/city/kit_errand.ogg"),
			"He texted the whole family except Mom.": preload("res://assets/audio/city/kit_errand_back.ogg"),
		},
		"door": {
			"Is there coffee on my shirt?": preload("res://assets/audio/city/kit_door.ogg"),
			"Good. First day.": preload("res://assets/audio/city/kit_door_back.ogg"),
		},
		"dog": {
			"He's a little shy with strangers.": preload("res://assets/audio/city/kit_dog.ogg"),
			"Oh. Guess he likes you.": preload("res://assets/audio/city/kit_dog_back.ogg"),
		},
	},
	"Vera": {
		"walk": {
			"I'll give you five bucks if you beat me up this hill.": preload("res://assets/audio/city/vera_walk.ogg"),
			"Downhill doesn't count.": preload("res://assets/audio/city/vera_walk_back.ogg"),
		},
		"errand": {
			"This city charges rent on a view of a wall.": preload("res://assets/audio/city/vera_errand.ogg"),
			"So I painted the ocean on it.": preload("res://assets/audio/city/vera_errand_back.ogg"),
		},
		"door": {
			"We're planning a surprise party.": preload("res://assets/audio/city/vera_door.ogg"),
			"He just invited himself.": preload("res://assets/audio/city/vera_door_back.ogg"),
		},
		"dog": {
			"I wanted a running partner.": preload("res://assets/audio/city/vera_dog.ogg"),
			"I got a professional sniffer.": preload("res://assets/audio/city/vera_dog_back.ogg"),
		},
	},
	"Dez": {
		"walk": {
			"Is it faster to walk or wait for the bus?": preload("res://assets/audio/city/dez_walk.ogg"),
			"Third time I've changed my mind.": preload("res://assets/audio/city/dez_walk_back.ogg"),
		},
		"errand": {
			"I'm delivering soup. On foot.": preload("res://assets/audio/city/dez_errand.ogg"),
			"Not a drop on me this time.": preload("res://assets/audio/city/dez_errand_back.ogg"),
		},
		"door": {
			"You see that cab try to park?": preload("res://assets/audio/city/dez_door.ogg"),
			"Even the meter backed up.": preload("res://assets/audio/city/dez_door_back.ogg"),
		},
		"dog": {
			"This is our third lap.": preload("res://assets/audio/city/dez_dog.ogg"),
			"She thinks it's a race.": preload("res://assets/audio/city/dez_dog_back.ogg"),
		},
	},
	"Lee": {
		"walk": {
			"Keep a foot off those rails when it's wet.": preload("res://assets/audio/city/lee_walk.ogg"),
			"Learned that one the expensive way.": preload("res://assets/audio/city/lee_walk_back.ogg"),
		},
		"errand": {
			"I keep my bike inside now.": preload("res://assets/audio/city/lee_errand.ogg"),
			"They left me the lock.": preload("res://assets/audio/city/lee_errand_back.ogg"),
		},
		"door": {
			"We're waiting for a ride.": preload("res://assets/audio/city/lee_door.ogg"),
			"Wrong side of the street again.": preload("res://assets/audio/city/lee_door_back.ogg"),
		},
		"dog": {
			"Give him a second. He's still learning.": preload("res://assets/audio/city/lee_dog.ogg"),
			"Good boy. That's it.": preload("res://assets/audio/city/lee_dog_back.ogg"),
		},
	},
	"Sal": {
		"ships": {
			"We come here after closing to watch the ships.": preload("res://assets/audio/city/sal_ships.ogg"),
			"Still watching the lights?": preload("res://assets/audio/city/sal_ships_back.ogg"),
		},
		"band": {
			"The last band just wrapped. We're walking home.": preload("res://assets/audio/city/sal_band.ogg"),
			"See you at the next show.": preload("res://assets/audio/city/sal_band_back.ogg"),
		},
		"walk": {
			"Best time to cross the bridge? Just before dawn.": preload("res://assets/audio/city/sal_walk.ogg"),
			"My dad took me every Sunday.": preload("res://assets/audio/city/sal_walk_back.ogg"),
		},
		"errand": {
			"Double shift. I can still hear the ice machine.": preload("res://assets/audio/city/sal_errand.ogg"),
			"You want my job?": preload("res://assets/audio/city/sal_errand_back.ogg"),
		},
		"door": {
			"We said one drink. Two hours ago.": preload("res://assets/audio/city/sal_door.ogg"),
			"We're still saying goodbye.": preload("res://assets/audio/city/sal_door_back.ogg"),
		},
		"dog": {
			"Let her smell your hand first.": preload("res://assets/audio/city/sal_dog.ogg"),
			"Now you're family.": preload("res://assets/audio/city/sal_dog_back.ogg"),
		},
	},
	"Mina": {
		"ships": {
			"We come here after closing to watch the ships.": preload("res://assets/audio/city/mina_ships.ogg"),
			"Still watching the lights?": preload("res://assets/audio/city/mina_ships_back.ogg"),
		},
		"band": {
			"The last band just wrapped. We're walking home.": preload("res://assets/audio/city/mina_band.ogg"),
			"See you at the next show.": preload("res://assets/audio/city/mina_band_back.ogg"),
		},
		"walk": {
			"Hear that crossing signal? Perfect tempo.": preload("res://assets/audio/city/mina_walk.ogg"),
			"I wrote a chorus to it.": preload("res://assets/audio/city/mina_walk_back.ogg"),
		},
		"errand": {
			"A gull just stole my entire sandwich.": preload("res://assets/audio/city/mina_errand.ogg"),
			"Left me the pickle.": preload("res://assets/audio/city/mina_errand_back.ogg"),
		},
		"door": {
			"We're trying to remember the drummer's name.": preload("res://assets/audio/city/mina_door.ogg"),
			"Frankie! I knew it started with an F.": preload("res://assets/audio/city/mina_door_back.ogg"),
		},
		"dog": {
			"She thinks every pocket has a treat.": preload("res://assets/audio/city/mina_dog.ogg"),
			"I mean, mine does.": preload("res://assets/audio/city/mina_dog_back.ogg"),
		},
	},
	"Ren": {
		"ships": {
			"We come here after closing to watch the ships.": preload("res://assets/audio/city/ren_ships.ogg"),
			"Still watching the lights?": preload("res://assets/audio/city/ren_ships_back.ogg"),
		},
		"band": {
			"The last band just wrapped. We're walking home.": preload("res://assets/audio/city/ren_band.ogg"),
			"See you at the next show.": preload("res://assets/audio/city/ren_band_back.ogg"),
		},
		"walk": {
			"I miss the old paper transfers.": preload("res://assets/audio/city/ren_walk.ogg"),
			"I used to draw on the backs.": preload("res://assets/audio/city/ren_walk_back.ogg"),
		},
		"errand": {
			"My watch says I need more steps.": preload("res://assets/audio/city/ren_errand.ogg"),
			"Has it seen these hills?": preload("res://assets/audio/city/ren_errand_back.ogg"),
		},
		"door": {
			"I needed a minute outside.": preload("res://assets/audio/city/ren_door.ogg"),
			"Yeah, better now. Thanks.": preload("res://assets/audio/city/ren_door_back.ogg"),
		},
		"dog": {
			"We were supposed to be home by six.": preload("res://assets/audio/city/ren_dog.ogg"),
			"He's got friends on every block.": preload("res://assets/audio/city/ren_dog_back.ogg"),
		},
	},
	"Jo": {
		"ships": {
			"We come here after closing to watch the ships.": preload("res://assets/audio/city/jo_ships.ogg"),
			"Still watching the lights?": preload("res://assets/audio/city/jo_ships_back.ogg"),
		},
		"band": {
			"The last band just wrapped. We're walking home.": preload("res://assets/audio/city/jo_band.ogg"),
			"See you at the next show.": preload("res://assets/audio/city/jo_band_back.ogg"),
		},
		"walk": {
			"You know where I get my best recordings?": preload("res://assets/audio/city/jo_walk.ogg"),
			"Under the tracks. Right as the train hits.": preload("res://assets/audio/city/jo_walk_back.ogg"),
		},
		"errand": {
			"Know a good place for coffee around here?": preload("res://assets/audio/city/jo_errand.ogg"),
			"I slept right through my stop.": preload("res://assets/audio/city/jo_errand_back.ogg"),
		},
		"door": {
			"We're settling a bet. Is a hot dog a sandwich?": preload("res://assets/audio/city/jo_door.ogg"),
			"Never mind. We're not ready.": preload("res://assets/audio/city/jo_door_back.ogg"),
		},
		"dog": {
			"He's listening for the cable car.": preload("res://assets/audio/city/jo_dog.ogg"),
			"He sings along with the bell.": preload("res://assets/audio/city/jo_dog_back.ogg"),
		},
	},
}


static var _neighbors := {
	"Kai": {
		"Launches are just past the beach, on the left.": preload("res://assets/audio/city/kai_first.ogg"),
		"See the fog bank? Wind's picking up.": preload("res://assets/audio/city/kai_repeat.ogg"),
	}.merged(CAST["Kit"]),
	"Sage": {
		"The trail south takes you up through the cypresses.": preload("res://assets/audio/city/sage_first.ogg"),
		"Hear those gulls?": preload("res://assets/audio/city/sage_repeat.ogg"),
	}.merged(CAST["June"]),
	"Eli": {
		"We saw porpoises under the bridge today!": preload("res://assets/audio/city/eli_first.ogg"),
		"Still looking for that perfect shot.": preload("res://assets/audio/city/eli_repeat.ogg"),
	}.merged(CAST["Lee"]),
	"Val": {
		"Headed up the trail? Take a layer.": preload("res://assets/audio/city/val_first.ogg"),
		"Still need gear? Try the counter.": preload("res://assets/audio/city/val_repeat.ogg"),
	}.merged(CAST["Val"]),
	"Cal": {
		"Watch the tide on West Beach.": preload("res://assets/audio/city/cal_first.ogg"),
		"Keep an eye out for harbor seals.": preload("res://assets/audio/city/cal_repeat.ogg"),
	}.merged(CAST["Dez"]),
	"Ines": {
		"I sold the fab for nine billion. They still won't let me change the shutters.": preload("res://assets/audio/city/ines_first.ogg"),
		"My dad painted those. I wouldn't change them either.": preload("res://assets/audio/city/ines_repeat.ogg"),
	}.merged(CAST["Mina"]),
	"Hugo": {
		"Every pane in that dormer came out of a school over in Oakland.": preload("res://assets/audio/city/hugo_first.ogg"),
		"That little wave in the glass? That's how you tell.": preload("res://assets/audio/city/hugo_repeat.ogg"),
	}.merged(CAST["Sal"]),
	"Sol": {
		"See that tower? My first server was up there. Nearly cooked the swifts.": preload("res://assets/audio/city/sol_first.ogg"),
		"Now the swifts have it to themselves.": preload("res://assets/audio/city/sol_repeat.ogg"),
	}.merged(CAST["Jo"]),
	"Cam": {
		"We bought the lot next door to keep the view open. Walk all the way out.": preload("res://assets/audio/city/cam_first.ogg"),
		"Past the fountain. You can see the bay from the rail.": preload("res://assets/audio/city/cam_repeat.ogg"),
	}.merged(CAST["Dez"]),
	"Niko": {
		"Our machines tend half the orchards in California. Here I prune by hand.": preload("res://assets/audio/city/niko_first.ogg"),
		"Look at that camellia. Missed a whole branch.": preload("res://assets/audio/city/niko_repeat.ogg"),
	}.merged(CAST["Ren"]),
	"Ash": {
		"That copper used to shine like a penny. Took eighty winters to go green.": preload("res://assets/audio/city/ash_first.ogg"),
		"They offered to polish it. Imagine.": preload("res://assets/audio/city/ash_repeat.ogg"),
	}.merged(CAST["Lee"]),
	"Nell": {
		"Chestnut? Through the back. Follow the green lights.": preload("res://assets/audio/city/nell_first.ogg"),
		"No, you don’t have to buy anything.": preload("res://assets/audio/city/nell_repeat.ogg"),
	}.merged(CAST["Mina"]),
	"Syd": {
		"Used to be forty steps up. Now I can roll a cart.": preload("res://assets/audio/city/syd_first.ogg"),
		"Fog sails water the trees up there.": preload("res://assets/audio/city/syd_repeat.ogg"),
	}.merged(CAST["Lee"]),
}


static func resident(who: String, greeting: String) -> Dictionary:
	# A market shopper may share a name but not a script with a local.
	var recordings: Dictionary = _neighbors.get(who, CAST.get(who, {}))
	return recordings if recordings.has(greeting) else {}


static func walker(actor: String, topic: String) -> Dictionary:
	# The greeting and follow-up stay first, as in the Mission profiles.
	return WALKERS[actor][topic].merged(CAST[actor])
