extends RefCounted
## Each listener effect has its own set of arguments and closing exercises.
## The composition journal records the effect and the chosen fragments independently.

const TOPICS := {
	"stance": {
		"label": "Stance",
		"description": "Attentive listeners improve their stance.",
		"points": [
			["Weight follows the feet", "Let your weight settle over your feet, and a push will have somewhere to go."],
			["Yield without falling", "A stance should give a little under pressure. A locked knee yields all at once."],
			["Keep a base when you turn", "A turn starts at the ground. If your feet argue with your shoulders, the ground wins."],
		],
		"closings": [
			["Hold Bow Stance", "Hold Bow Stance in the yard and notice where you carry extra tension."],
			["Try the other side", "Take your favorite stance on the other side. The awkward side has something to teach."],
		],
	},
	"footwork": {
		"label": "Footwork",
		"description": "Attentive listeners improve their footwork.",
		"points": [
			["Watch where weight falls", "Watch where the weight settles before you decide where to move."],
			["Leave a way back", "Take a step you can recover from. The step after it is part of the first."],
			["Make one quiet step", "A quiet step tells you that you put your weight where you meant to."],
		],
		"closings": [
			["Cross the hall in silence", "Cross this hall and see how few people can hear your feet."],
			["Walk the edge of a shadow", "Follow the edge of a shadow in the yard. Turn without crossing it."],
		],
	},
	"striking": {
		"label": "Striking",
		"description": "Attentive listeners improve their striking.",
		"points": [
			["Power starts at the ground", "Power starts in a steady base. The hands carry it the last little way."],
			["Finish inside your reach", "A good strike ends where you can still take the next step."],
			["Use only the force you need", "When you spend all your force on the first blow, you borrow trouble for the second."],
		],
		"closings": [
			["Practise at half speed", "Try the movement at half speed and stop at the point where you usually overreach."],
			["Show a junior how you recover", "Show a younger disciple how you return to guard after a strike."],
		],
	},
	"breathing": {
		"label": "Breathing",
		"description": "Attentive listeners improve their breathing.",
		"points": [
			["Begin with the breath", "Settle your breath before you try to settle the world around you."],
			["Notice when it catches", "Watch for the moment you hold your breath. The body often knows trouble first."],
			["Find an ordinary rhythm", "Learn the breath you can keep while carrying water. That is the one you can rely on."],
		],
		"closings": [
			["Count ten breaths", "Before your next chore, stop long enough to count ten steady breaths."],
			["Match breath to steps", "On the way to supper, find a pace you can keep without changing your breath."],
		],
	},
	"scripture": {
		"label": "Scripture",
		"description": "Attentive listeners improve their understanding of scripture.",
		"points": [
			["Read a line slowly", "Stay with a single line until you can say what it asks of you today."],
			["Carry the words into a chore", "A line you remember while sweeping will serve you better than a page you leave on the cushion."],
			["Ask about the difficult word", "The word you want to skip is often the one worth asking about."],
		],
		"closings": [
			["Copy one line", "Copy one line of scripture tonight. Leave enough room for each stroke."],
			["Bring a question tomorrow", "Find a line that puzzles you and bring one honest question to the Pavilion tomorrow."],
		],
	},
	"strength": {
		"label": "Strength",
		"description": "Attentive listeners improve their strength for martial practice and physical work.",
		"points": [
			["Carry the load close", "A burden held close lets your feet and back share the work."],
			["Grow through ordinary work", "Strength grows a little on every trip to the well, if you carry the bucket well."],
			["Leave enough for the next trip", "A day's work asks what you can lift ten times."],
		],
		"closings": [
			["Carry two balanced buckets", "At the well, distribute the water evenly before taking your first step."],
			["Change hands halfway", "Carry your next load with the other hand halfway up the path and notice the difference."],
		],
	},
	"morale": {
		"label": "Lift spirits",
		"description": "Attentive listeners leave in a better mood.",
		"points": [
			["Name something that went well", "Remember something that went well today. Someone made it happen, though they may never be thanked."],
			["Leave room for tomorrow", "A hard day ends. Leave a little room in your thoughts for what tomorrow might bring."],
			["Find an ordinary pleasure", "The bowl is warm, and someone saved you a place. Take the pleasure while it is offered."],
		],
		"closings": [
			["Thank a fellow disciple", "At supper, thank one person whose work made your day a little easier."],
			["Make room on the bench", "Leave room beside you at supper and ask the next person who sits how their day went."],
		],
	},
	"calm": {
		"label": "Settle fears and tempers",
		"description": "Attentive listeners feel less fear and anger.",
		"points": [
			["Wait before answering", "Wait one breath before you answer an angry word. You will have more to choose from."],
			["Name what you are afraid of", "Name what you saw and what you fear might happen. Each deserves its own words."],
			["Look to the next task", "When your thoughts run ahead, find the next small thing your hands can do."],
		],
		"closings": [
			["Make tea before talking", "If someone angered you today, put the water on before you speak to them."],
			["Sit through one bell", "Listen until the next bell fades, then decide what still needs your attention."],
		],
	},
}

const TECHNIQUE := {
	"description": "Attentive listeners who meet the requirements make progress toward learning this technique.",
	"points": [
		["Begin with the opening", "In %s, the opening settles your balance. Give it the time you would give the last movement."],
		["Watch the transition", "The heart of %s is in the change between movements. Watch where the weight goes."],
		["Read your partner", "In %s, watch your partner long enough to see what the next movement answers."],
	],
	"closings": [
		["Shadow the opening slowly", "Practise the opening of %s at half speed until you can say where each step belongs."],
		["Leave one movement for tomorrow", "Remember the movement in %s you found hardest. Bring it to the yard tomorrow."],
	],
}


static func options(teacher, cultivation) -> Array:
	var out: Array = TOPICS.keys()
	for id in teacher.techniques:
		if cultivation.by_id.has(id):
			out.append("technique:" + str(id))
	return out


static func definition(effect: String, teacher, cultivation) -> Dictionary:
	if TOPICS.has(effect):
		return TOPICS[effect]
	if effect.begins_with("technique:"):
		var id := effect.trim_prefix("technique:")
		if id in teacher.techniques and cultivation.by_id.has(id):
			var data := TECHNIQUE.duplicate()
			data["tech"] = id
			data["label"] = str(cultivation.by_id[id]["name"])
			return data
	return {}


static func spoken_line(data: Dictionary, fragment: Array) -> String:
	return str(fragment[1]) % data["label"] if data.has("tech") else str(fragment[1])
