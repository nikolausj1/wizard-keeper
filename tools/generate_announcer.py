#!/usr/bin/env python3
"""Design-time announcer clip generation (ElevenLabs) — see PRD and
Announcer Overhaul Plan.md.

Generates the Charlie voice pack for the in-game announcer: name call-outs,
number bursts, round stamps, and the three purpose-written tiers
(1 Classic, 2 Cheeky, 3 Spicy). Tier 3 contains profanity and is written to
Sources/App/Resources/AnnouncerSpicy/, which ONLY the TrashTalkKeeper
(18+) target bundles. The 13+ WizardKeeper target gets a milder top tier,
Savage, written to Sources/App/Resources/AnnouncerSavage/ under the same
tier-3 filenames (see TAILS_SAVAGE). The old five-bucket corpus and the seg_* connective clips
were retired in the 2026-07-25 rewrite (score-rundown broadcast).

Resumable: existing non-empty files are skipped. Writes manifest.json with
tail-variant counts so the app can pick clips without directory scans.

Usage: source ~/.secrets/api-keys.env && python3 tools/generate_announcer.py

Optional environment variables (all unset = the behavior above, unchanged):
  ANNOUNCER_STAGE=<dir>   Write nothing into the repo. Every clip that needs
                          generating goes to <dir>/<Folder>/<voice>/<file>
                          (Folder = Announcer, AnnouncerSpicy, AnnouncerSavage)
                          and manifest.json to <dir>/Announcer/manifest.json.
                          A clip needs generating when it is missing from the
                          real repo folder (size over 1000 bytes) or matches a
                          force prefix. Clips already staged are skipped, so a
                          staged run is resumable.
  ANNOUNCER_FORCE=<p1,p2> Comma-separated filename prefixes (for example
                          tail_2_,leadin_2_) regenerated even if they exist in
                          the repo. Without ANNOUNCER_STAGE they are rewritten
                          in place, and a rerun regenerates them again.
  ANNOUNCER_DRY_RUN=1     Print clips-to-generate per folder and the total
                          character count, call no API, write nothing. Does not
                          need ELEVENLABS_API_KEY.
"""
import json
import os
import sys
import time
import urllib.request

STAGE = os.environ.get("ANNOUNCER_STAGE") or None
FORCE = tuple(p.strip() for p in os.environ.get("ANNOUNCER_FORCE", "").split(",") if p.strip())
DRY_RUN = os.environ.get("ANNOUNCER_DRY_RUN") == "1"

API_KEY = os.environ.get("ELEVENLABS_API_KEY")
if not API_KEY and not DRY_RUN:
    sys.exit("ELEVENLABS_API_KEY not set — source ~/.secrets/api-keys.env")

OUT_ROOT = os.path.join(os.path.dirname(__file__), "..", "Sources", "App", "Resources", "Announcer")
# Spicy (tier 3) clips live in a sibling folder bundled only by the 18+
# TrashTalkKeeper target — see project.yml and Announcer.swift's
# resolvedURL fallbacks.
OUT_SPICY = os.path.join(os.path.dirname(__file__), "..", "Sources", "App", "Resources", "AnnouncerSpicy")
# Jessica ("cgSgspJ2msm6clMCkdW9") retired 2026-07-12 per Justin — single
# male voice pack. Keep the ID here if she ever gets a comeback tour.
# Savage (the 13+ top tier) lives in its own sibling folder, bundled by
# the 13+ targets in place of AnnouncerSpicy.
OUT_SAVAGE = os.path.join(os.path.dirname(__file__), "..", "Sources", "App", "Resources", "AnnouncerSavage")
VOICES = {"charlie": "IKne3meq5aSn9XLyUdCD"}
MODEL = "eleven_multilingual_v2"

# --- Names ------------------------------------------------------------
# (slug, spoken text) — spoken text carries pronunciation fixes.
FAMILY = [
    ("darren", "Darren"), ("nikki", "Nikki"), ("matt", "Matt"), ("mark", "Mark"),
    ("marco", "Marco"), ("justin", "Justin"), ("sheena", "Sheena"), ("cami", "Cammy"),
    ("trygve", "Trigvee"), ("chase", "Chase"), ("vinny", "Vinny"), ("tucker", "Tucker"),
    ("hank", "Hank"), ("cashton", "Cashton"), ("julie", "Julie"), ("ruthie", "Ruthie"),
    ("mae", "May"), ("jeff", "Jeff"), ("sherry", "Sherry"), ("pop", "Pop"),
    ("nana", "Nanna"), ("jessica", "Jessica"), ("alex", "Alex"), ("chris", "Chris"),
    ("alice", "Alice"), ("jess", "Jess"), ("sharon", "Sharon"), ("jeffery", "Jeffery"),
    ("ben", "Ben"), ("leslie", "Leslie"), ("jake", "Jake"), ("annie", "Annie"),
]
COMMON = [(n, n.capitalize()) for n in [
    "john", "mike", "dave", "bob", "bill", "tom", "jim", "joe", "steve", "dan",
    "paul", "kevin", "brian", "scott", "eric", "ryan", "josh", "andy", "sam", "nick",
    "tony", "adam", "kyle", "tyler", "jack", "mary", "linda", "susan", "karen", "lisa",
    "amy", "sarah", "emily", "emma", "katie", "rachel", "megan", "ashley",
    "kelly", "grandma", "grandpa", "mom", "dad",
]]

# App Store name expansion (2026-07-25): ~300 common US first names with
# pronunciation fixes, generated AFTER everything else (lowest priority
# in a resumable run). EXPANSION_ALIASES fold alternate spellings into
# these clips, merged into the manifest aliases below.
EXPANSION = [
    ("william", "William"),
    ("james", "James"),
    ("michael", "Michael"),
    ("richard", "Richard"),
    ("joseph", "Joseph"),
    ("christopher", "Christopher"),
    ("donald", "Donald"),
    ("edward", "Edward"),
    ("ronald", "Ronald"),
    ("jason", "Jason"),
    ("larry", "Larry"),
    ("roger", "Roger"),
    ("gerald", "Gerald"),
    ("arnold", "Arnold"),
    ("willie", "Willie"),
    ("dennis", "Dennis"),
    ("roy", "Roy"),
    ("ralph", "Ralph"),
    ("eugene", "Eugene"),
    ("harry", "Harry"),
    ("douglas", "Douglas"),
    ("frank", "Frank"),
    ("stanley", "Stanley"),
    ("norman", "Norman"),
    ("victor", "Victor"),
    ("martin", "Martin"),
    ("herbert", "Herbert"),
    ("francis", "Francis"),
    ("alan", "Alan"),
    ("curtis", "Curtis"),
    ("clarence", "Clarence"),
    ("milton", "Milton"),
    ("chester", "Chester"),
    ("vernon", "Vernon"),
    ("herman", "Herman"),
    ("lloyd", "Lloyd"),
    ("cecil", "Cecil"),
    ("otis", "Otis"),
    ("walter", "Walter"),
    ("patricia", "Patricia"),
    ("jennifer", "Jennifer"),
    ("barbara", "Barbara"),
    ("dorothy", "Dorothy"),
    ("helen", "Helen"),
    ("donna", "Donna"),
    ("ruth", "Ruth"),
    ("laura", "Laura"),
    ("kimberly", "Kimberly"),
    ("shirley", "Shirley"),
    ("angela", "Angela"),
    ("brenda", "Brenda"),
    ("stephanie", "Stephanie"),
    ("catherine", "Catherine"),
    ("marie", "Marie"),
    ("janet", "Janet"),
    ("ann", "Ann"),
    ("diane", "Diane"),
    ("victoria", "Victoria"),
    ("pamela", "Pamela"),
    ("debra", "Debra"),
    ("judy", "Judy"),
    ("teresa", "Teresa"),
    ("cheryl", "Cheryl"),
    ("andrea", "Andrea"),
    ("doris", "Doris"),
    ("jacqueline", "Jacqueline"),
    ("edna", "Edna"),
    ("lois", "Lois"),
    ("myrtle", "Myrtle"),
    ("opal", "Opal"),
    ("hazel", "Hazel"),
    ("ida", "Ida"),
    ("agnes", "Agnes"),
    ("gladys", "Gladys"),
    ("viola", "Viola"),
    ("liam", "Liam"),
    ("noah", "Noah"),
    ("mason", "Mason"),
    ("lucas", "Lucas"),
    ("jackson", "Jackson"),
    ("oliver", "Oliver"),
    ("gavin", "Gavin"),
    ("dylan", "Dylan"),
    ("austin", "Austin"),
    ("colton", "Colton"),
    ("carter", "Carter"),
    ("owen", "Owen"),
    ("jaxon", "Jaxon"),
    ("brody", "Brody"),
    ("landon", "Landon"),
    ("bryce", "Bryce"),
    ("hudson", "Hudson"),
    ("isaiah", "Isaiah"),
    ("levi", "Levi"),
    ("jace", "Jace"),
    ("bentley", "Bentley"),
    ("olivia", "Olivia"),
    ("ava", "Ava"),
    ("isabella", "Isabella"),
    ("charlotte", "Charlotte"),
    ("harper", "Harper"),
    ("ella", "Ella"),
    ("grace", "Grace"),
    ("riley", "Riley"),
    ("lily", "Lily"),
    ("hannah", "Hannah"),
    ("avery", "Avery"),
    ("kayla", "Kayla"),
    ("madison", "Madison"),
    ("savannah", "Savannah"),
    ("taylor", "Taylor"),
    ("peyton", "Peyton"),
    ("bailey", "Bailey"),
    ("kaitlyn", "Kaitlyn"),
    ("alexis", "Alexis"),
    ("natalie", "Natalie"),
    ("jasmine", "Jasmine"),
    ("willow", "Willow"),
    ("violet", "Violet"),
    ("jose", "Ho-zay"),
    ("luis", "Loo-ees"),
    ("juan", "Wahn"),
    ("javier", "Ha-vee-air"),
    ("ricardo", "Ricardo"),
    ("alejandro", "Ah-leh-han-dro"),
    ("francisco", "Francisco"),
    ("pedro", "Pedro"),
    ("rafael", "Rah-fah-el"),
    ("diego", "Dee-ay-go"),
    ("mario", "Mario"),
    ("ramon", "Rah-moan"),
    ("alberto", "Alberto"),
    ("gustavo", "Goo-stah-vo"),
    ("cesar", "Say-zar"),
    ("rodrigo", "Rodrigo"),
    ("salvador", "Salvador"),
    ("esteban", "Es-teh-bahn"),
    ("mateo", "Mah-tay-oh"),
    ("gabriel", "Gabriel"),
    ("marcos", "Marcos"),
    ("enrique", "En-ree-kay"),
    ("jesus", "Hey-zoos"),
    ("maria", "Mah-ree-ah"),
    ("guadalupe", "Gwa-dah-loo-pay"),
    ("carmen", "Carmen"),
    ("isabel", "Isabel"),
    ("adriana", "Ah-dree-ah-nah"),
    ("alejandra", "Ah-leh-han-drah"),
    ("monica", "Monica"),
    ("sofia", "So-fee-ah"),
    ("ximena", "Hee-may-nah"),
    ("camila", "Kah-mee-lah"),
    ("lucia", "Loo-see-ah"),
    ("dolores", "Doh-lo-res"),
    ("marisol", "Mah-ree-sol"),
    ("alicia", "Ah-lee-see-ah"),
    ("consuelo", "Con-sway-lo"),
    ("luz", "Looz"),
    ("nayeli", "Nah-yeh-lee"),
    ("xiomara", "See-oh-mah-rah"),
    ("lupe", "Loo-pay"),
    ("pepe", "Peh-peh"),
    ("memo", "Meh-moh"),
    ("paco", "Pah-koh"),
    ("darnell", "Darnell"),
    ("deshawn", "Deh-shawn"),
    ("marcus", "Marcus"),
    ("andre", "Ahn-dray"),
    ("tyrone", "Ty-rone"),
    ("jerome", "Juh-rome"),
    ("reginald", "Reginald"),
    ("tyree", "Ty-ree"),
    ("kareem", "Kah-reem"),
    ("darius", "Dare-ee-us"),
    ("lamar", "Luh-mar"),
    ("rashad", "Rah-shod"),
    ("antoine", "An-twahn"),
    ("deion", "Dee-on"),
    ("keyshawn", "Kee-shawn"),
    ("marquis", "Mar-keese"),
    ("rasheed", "Rah-sheed"),
    ("terrance", "Terrance"),
    ("dashawn", "Duh-shawn"),
    ("aaliyah", "Ah-lee-ah"),
    ("imani", "Ee-mah-nee"),
    ("latoya", "Luh-toy-ah"),
    ("shanice", "Shuh-neese"),
    ("tanisha", "Tuh-nee-shah"),
    ("jada", "Jay-dah"),
    ("latasha", "Luh-tah-shah"),
    ("precious", "Precious"),
    ("tia", "Tee-ah"),
    ("zuri", "Zoor-ee"),
    ("aisha", "Ah-ee-shah"),
    ("danielle", "Dan-yell"),
    ("jazmine", "Jazz-meen"),
    ("laquita", "Luh-kee-tah"),
    ("raven", "Raven"),
    ("tiffany", "Tiffany"),
    ("wei", "Way"),
    ("jun", "Joon"),
    ("hiro", "Hee-ro"),
    ("daiki", "Dye-kee"),
    ("jin", "Jin"),
    ("wang", "Wong"),
    ("feng", "Fung"),
    ("hao", "How"),
    ("kai", "Kye"),
    ("takashi", "Tah-kah-shee"),
    ("akira", "Ah-kee-rah"),
    ("masato", "Mah-sah-toh"),
    ("haruto", "Hah-roo-toh"),
    ("tran", "Trahn"),
    ("huy", "Hwee"),
    ("anh", "Ahn"),
    ("khang", "Kahng"),
    ("cuong", "Kwong"),
    ("mei", "May"),
    ("ling", "Ling"),
    ("yan", "Yahn"),
    ("yuki", "You-kee"),
    ("hana", "Hah-nah"),
    ("emi", "Eh-mee"),
    ("yui", "You-ee"),
    ("seoyeon", "Suh-yun"),
    ("eun", "Uhn"),
    ("mina", "Mee-nah"),
    ("linh", "Lin"),
    ("lan", "Lahn"),
    ("kim", "Kim"),
    ("raj", "Rahj"),
    ("amit", "Uh-meet"),
    ("rohan", "Ro-hahn"),
    ("sanjay", "Sun-jye"),
    ("ajay", "Uh-jay"),
    ("rahul", "Rah-hool"),
    ("anil", "Uh-neel"),
    ("ashok", "Uh-shoke"),
    ("pradeep", "Pruh-deep"),
    ("mohan", "Mo-hun"),
    ("kiran", "Keer-un"),
    ("rajesh", "Ruh-jesh"),
    ("manoj", "Muh-nohj"),
    ("vivek", "Vih-vake"),
    ("karan", "Kuh-run"),
    ("aryan", "Ar-yun"),
    ("kabir", "Kuh-beer"),
    ("siddharth", "Sid-arth"),
    ("uday", "Oo-dye"),
    ("akash", "Uh-kahsh"),
    ("gaurav", "Gow-ruv"),
    ("ahmed", "Ah-med"),
    ("hassan", "Huh-sahn"),
    ("omar", "Oh-mar"),
    ("imran", "Im-rahn"),
    ("zain", "Zayn"),
    ("usman", "Oos-mahn"),
    ("kamal", "Kuh-mahl"),
    ("priya", "Pree-yah"),
    ("anjali", "Un-jah-lee"),
    ("kavita", "Kuh-vih-tah"),
    ("pooja", "Poo-jah"),
    ("meera", "Mee-rah"),
    ("divya", "Div-yah"),
    ("sushma", "Soosh-mah"),
    ("geeta", "Gee-tah"),
    ("radha", "Rah-dah"),
    ("uma", "Oo-mah"),
    ("indira", "In-deer-ah"),
    ("ritu", "Ree-too"),
    ("shanti", "Shan-tee"),
    ("vandana", "Vun-dah-nah"),
    ("zainab", "Zay-nub"),
    ("amina", "Uh-mee-nah"),
    ("noor", "Noor"),
    ("sara", "Sah-rah"),
    ("siobhan", "Shiv-awn"),
    ("liz", "Liz"),
    ("beth", "Beth"),
    ("cathy", "Cathy"),
    ("peggy", "Peggy"),
    ("pat", "Pat"),
    ("jenny", "Jenny"),
    ("vicky", "Vicky"),
    ("gabby", "Gabby"),
    ("stevie", "Stevie"),
    ("bobby", "Bobby"),
    ("tommy", "Tommy"),
    ("ronnie", "Ronnie"),
    ("timmy", "Timmy"),
    ("chuck", "Chuck"),
    ("gus", "Gus"),
    ("toni", "Toni"),
    ("tammy", "Tammy"),
    ("robbie", "Robbie"),
    ("zach", "Zach"),
    ("jon", "Jon"),
    ("stan", "Stan"),
    ("marty", "Marty"),
    ("uncle", "Uncle"),
    ("auntie", "Auntie"),
    ("coach", "Coach"),
    ("champ", "Champ"),
    ("rookie", "Rookie"),
    ("jonathan", "Jonathan"),
    ("zachary", "Zackary"),
]
EXPANSION_ALIASES = {
 "kaitlin": "kaitlyn",
 "caitlyn": "kaitlyn",
 "jonathon": "jonathan",
 "stephan": "stevie",
 "zack": "zach",
 "robby": "robbie",
 "timothy": "timmy",
 "ahmad": "ahmed",
 "shivon": "siobhan",
 "chevonne": "siobhan",
 "javy": "javier",
 "dashaun": "dashawn",
 "deshaun": "deshawn",
 "keshawn": "keyshawn",
 "keshaun": "keyshawn",
 "marquise": "marquis",
 "madisyn": "madison",
 "peyten": "peyton",
 "payton": "peyton",
 "jaxson": "jaxon",
 "kolton": "colton",
 "izabella": "isabella",
 "bella": "isabella",
 "ellah": "ella",
 "charlette": "charlotte",
 "lillie": "lily",
 "alexus": "alexis",
 "alexi": "alexis",
 "natalee": "natalie",
 "nathalie": "natalie",
 "jazmin": "jazmine",
 "ximenna": "ximena",
 "jimena": "ximena",
 "xiomera": "xiomara",
 "siomara": "xiomara",
 "marysol": "marisol",
 "cesare": "cesar",
 "tyreek": "tyree",
 "tyriq": "tyree",
 "aliyah": "aaliyah",
 "aleeyah": "aaliyah",
 "imane": "imani",
 "iman": "imani",
 "latonya": "latoya",
 "shanise": "shanice",
 "danyelle": "danielle",
 "rayvin": "raven",
 "ravyn": "raven",
 "tiffanie": "tiffany",
 "tiffani": "tiffany",
 "jaeda": "jada",
 "jayda": "jada",
 "ayesha": "aisha",
 "zaynab": "zainab",
 "sanjai": "sanjay",
 "sunjay": "sanjay",
 "preeya": "priya",
 "pria": "priya",
 "anjalee": "anjali",
 "divia": "divya",
 "mira": "meera",
 "kavitha": "kavita",
 "hasan": "hassan",
 "sidharth": "siddharth",
 "sidarth": "siddharth",
 "akaash": "akash",
 "kieran": "kiran"
}


# Name expansion round 2 (2026-12-10): English and German launch coverage.
# ENGLISH_MORE closes common US/UK/Australian gaps (plus classic Aussie
# nicknames, a deliberate touch for the Australian announcer); GERMAN_NAMES
# covers DACH first names across generations plus family words, in correct
# German spelling (the voice model is multilingual). Both are generated LAST.
# Each slug is exactly what the app's lookup folds a typed name to (trim,
# diacritic-insensitive fold, lowercase). Slugs already in the manifest were
# dropped; shared names (Anna, Max, ...) are recorded once, English first.
ENGLISH_MORE = [
    ("david", "David"), ("daniel", "Daniel"), ("thomas", "Thomas"), ("robert", "Robert"),
    ("matthew", "Matthew"), ("andrew", "Andrew"), ("anthony", "Anthony"),
    ("elizabeth", "Elizabeth"), ("charles", "Charles"), ("michelle", "Michelle"),
    ("amanda", "Amanda"), ("melissa", "Melissa"), ("nicole", "Nicole"), ("heather", "Heather"),
    ("lauren", "Lauren"), ("brandon", "Brandon"), ("jacob", "Jacob"), ("ethan", "Ethan"),
    ("charlie", "Charlie"), ("oscar", "Oscar"), ("lachlan", "Lockland"), ("hamish", "Hamish"),
    ("angus", "Angus"), ("callum", "Callum"), ("cooper", "Cooper"), ("matilda", "Matilda"),
    ("isla", "Eyela"), ("chloe", "Kloey"), ("zoe", "Zoey"), ("ruby", "Ruby"), ("sienna", "Sienna"),
    ("poppy", "Poppy"), ("benjamin", "Benjamin"), ("samuel", "Samuel"), ("joshua", "Joshua"),
    ("nathan", "Nathan"), ("nathaniel", "Nathaniel"), ("jordan", "Jordan"), ("jonah", "Jonah"),
    ("aaron", "Aaron"), ("adrian", "Adrian"), ("alexander", "Alexander"), ("tyson", "Tyson"),
    ("jesse", "Jesse"), ("jeremy", "Jeremy"), ("gregory", "Gregory"), ("greg", "Greg"),
    ("craig", "Craig"), ("glenn", "Glenn"), ("graham", "Graham"), ("gary", "Gary"),
    ("garry", "Garry"), ("barry", "Barry"), ("terry", "Terry"), ("wayne", "Wayne"),
    ("warren", "Warren"), ("trevor", "Trevor"), ("neil", "Neil"), ("ian", "Ian"),
    ("colin", "Colin"), ("keith", "Keith"), ("kenneth", "Kenneth"), ("peter", "Peter"),
    ("simon", "Simon"), ("stuart", "Stuart"), ("stephen", "Stephen"), ("steven", "Steven"),
    ("tim", "Tim"), ("todd", "Todd"), ("troy", "Troy"), ("shane", "Shane"), ("shaun", "Shaun"),
    ("sean", "Sean"), ("dean", "Dean"), ("russell", "Russell"), ("ross", "Ross"), ("rob", "Rob"),
    ("les", "Les"), ("lee", "Lee"), ("leo", "Leo"), ("lewis", "Lewis"), ("louis", "Louis"),
    ("luke", "Luke"), ("max", "Max"), ("mitchell", "Mitchell"), ("mitch", "Mitch"),
    ("nolan", "Nolan"), ("patrick", "Patrick"), ("phil", "Phil"), ("rhys", "Reece"),
    ("ronan", "Ronan"), ("seth", "Seth"), ("spencer", "Spencer"), ("tristan", "Tristan"),
    ("vincent", "Vincent"), ("wade", "Wade"), ("xavier", "Zayvier"), ("zane", "Zane"),
    ("hugo", "Hugo"), ("henry", "Henry"), ("hunter", "Hunter"), ("isaac", "Isaac"),
    ("jayden", "Jayden"), ("joel", "Joel"), ("jude", "Jude"), ("kane", "Kane"), ("logan", "Logan"),
    ("aidan", "Aidan"), ("brendan", "Brendan"), ("declan", "Declan"), ("finn", "Finn"),
    ("mackenzie", "Mackenzie"), ("sebastian", "Sebastian"), ("tobias", "Tobias"), ("toby", "Toby"),
    ("travis", "Travis"), ("bradley", "Bradley"), ("brett", "Brett"), ("bruce", "Bruce"),
    ("cameron", "Cameron"), ("chad", "Chad"), ("cody", "Cody"), ("corey", "Corey"),
    ("damien", "Damien"), ("dominic", "Dominic"), ("evan", "Evan"), ("gordon", "Gordon"),
    ("grant", "Grant"), ("jamie", "Jamie"), ("jared", "Jared"), ("jay", "Jay"), ("kerry", "Kerry"),
    ("leon", "Leon"), ("theo", "Theo"), ("abigail", "Abigail"), ("alison", "Alison"),
    ("amber", "Amber"), ("amelia", "Amelia"), ("anita", "Anita"), ("annabelle", "Annabelle"),
    ("april", "April"), ("audrey", "Audrey"), ("bethany", "Bethany"), ("brittany", "Brittany"),
    ("caitlin", "Caitlin"), ("caroline", "Caroline"), ("christina", "Christina"),
    ("christine", "Christine"), ("claire", "Claire"), ("courtney", "Courtney"),
    ("deborah", "Deborah"), ("denise", "Denise"), ("ellie", "Ellie"), ("emilia", "Emilia"),
    ("eva", "Eva"), ("evelyn", "Evelyn"), ("fiona", "Fiona"), ("georgia", "Georgia"),
    ("gemma", "Gemma"), ("hayley", "Hayley"), ("holly", "Holly"), ("imogen", "Imogen"),
    ("isabelle", "Isabelle"), ("jade", "Jade"), ("jane", "Jane"), ("jemima", "Juh-my-ma"),
    ("jodie", "Jodie"), ("joanne", "Joanne"), ("julia", "Julia"), ("kate", "Kate"),
    ("katherine", "Katherine"), ("kathleen", "Kathleen"), ("kathryn", "Kathryn"),
    ("kylie", "Kylie"), ("leah", "Leah"), ("lucy", "Lucy"), ("lydia", "Lydia"),
    ("madeleine", "Madeleine"), ("maddie", "Maddie"), ("margaret", "Margaret"), ("mia", "Mia"),
    ("mikayla", "Mikayla"), ("molly", "Molly"), ("natasha", "Natasha"), ("nina", "Nina"),
    ("phoebe", "Phoebe"), ("rebecca", "Rebecca"), ("renee", "Renee"), ("rose", "Rose"),
    ("rosie", "Rosie"), ("sally", "Sally"), ("samantha", "Samantha"), ("sandra", "Sandra"),
    ("scarlett", "Scarlett"), ("sophie", "Sophie"), ("stella", "Stella"), ("tahlia", "Tah-lee-a"),
    ("tegan", "Tee-gan"), ("vanessa", "Vanessa"), ("veronica", "Veronica"), ("wendy", "Wendy"),
    ("yvonne", "Yvonne"), ("zara", "Zara"), ("anna", "Anna"), ("brooke", "Brooke"),
    ("claudia", "Claudia"), ("edith", "Edith"), ("frances", "Frances"), ("georgina", "Georgina"),
    ("ivy", "Ivy"), ("jacinta", "Jacinta"), ("louise", "Louise"), ("sabrina", "Sabrina"),
    ("davo", "Davo"), ("dazza", "Dazza"), ("shazza", "Shazza"), ("bazza", "Bazza"),
    ("gazza", "Gazza"), ("macca", "Macca"), ("johnno", "Johnno"), ("robbo", "Robbo"),
    ("thommo", "Thommo"), ("stevo", "Stevo"), ("jacko", "Jacko"), ("smithy", "Smithy"),
    ("wazza", "Wazza"), ("kezza", "Kezza"), ("tezza", "Tezza"), ("jonesy", "Jonesy"),
    ("fitzy", "Fitzy"), ("benno", "Benno"), ("mazza", "Mazza"), ("jimmy", "Jimmy"),
    ("johnny", "Johnny"), ("danny", "Danny"), ("billy", "Billy"), ("freddie", "Freddie"),
    ("archie", "Archie"), ("alfie", "Alfie"), ("teddy", "Teddy"), ("sammy", "Sammy"),
    ("sazza", "Sazza"),
]

GERMAN_NAMES = [
    ("hans", "Hans"), ("klaus", "Klaus"), ("wolfgang", "Wolfgang"), ("jurgen", "Jürgen"),
    ("gunter", "Günter"), ("dieter", "Dieter"), ("horst", "Horst"), ("manfred", "Manfred"),
    ("uwe", "Uwe"), ("helmut", "Helmut"), ("werner", "Werner"), ("heinz", "Heinz"),
    ("gerhard", "Gerhard"), ("karl", "Karl"), ("rolf", "Rolf"), ("rainer", "Rainer"),
    ("bernd", "Bernd"), ("jorg", "Jörg"), ("stefan", "Stefan"), ("matthias", "Matthias"),
    ("christian", "Christian"), ("dirk", "Dirk"), ("holger", "Holger"), ("thorsten", "Thorsten"),
    ("olaf", "Olaf"), ("carsten", "Carsten"), ("jens", "Jens"), ("sven", "Sven"), ("lars", "Lars"),
    ("nils", "Nils"), ("jan", "Jan"), ("florian", "Florian"), ("marcel", "Marcel"),
    ("bjorn", "Björn"), ("jonas", "Jonas"), ("lukas", "Lukas"), ("luca", "Luca"),
    ("felix", "Felix"), ("maximilian", "Maximilian"), ("moritz", "Moritz"), ("niklas", "Niklas"),
    ("philipp", "Philipp"), ("fabian", "Fabian"), ("julian", "Julian"), ("elias", "Elias"),
    ("jannik", "Jannik"), ("henrik", "Henrik"), ("hendrik", "Hendrik"), ("johannes", "Johannes"),
    ("josef", "Josef"), ("franz", "Franz"), ("sepp", "Sepp"), ("fritz", "Fritz"), ("otto", "Otto"),
    ("ernst", "Ernst"), ("erich", "Erich"), ("rudolf", "Rudolf"), ("siegfried", "Siegfried"),
    ("gottfried", "Gottfried"), ("hartmut", "Hartmut"), ("lutz", "Lutz"), ("ulrich", "Ulrich"),
    ("wilhelm", "Wilhelm"), ("friedrich", "Friedrich"), ("georg", "Georg"),
    ("heinrich", "Heinrich"), ("hermann", "Hermann"), ("reinhard", "Reinhard"), ("egon", "Egon"),
    ("konrad", "Konrad"), ("volker", "Volker"), ("wilfried", "Wilfried"), ("detlef", "Detlef"),
    ("bodo", "Bodo"), ("jochen", "Jochen"), ("joachim", "Joachim"), ("norbert", "Norbert"),
    ("armin", "Armin"), ("axel", "Axel"), ("bastian", "Bastian"), ("pascal", "Pascal"),
    ("raphael", "Raphael"), ("sandro", "Sandro"), ("steffen", "Steffen"),
    ("christoph", "Christoph"), ("lennart", "Lennart"), ("linus", "Linus"), ("jakob", "Jakob"),
    ("emil", "Emil"), ("anton", "Anton"), ("ole", "Ole"), ("mats", "Mats"), ("silas", "Silas"),
    ("marvin", "Marvin"), ("maurice", "Maurice"), ("nico", "Nico"), ("yannick", "Yannick"),
    ("jorn", "Jörn"), ("gerd", "Gerd"), ("kurt", "Kurt"), ("lothar", "Lothar"),
    ("eberhard", "Eberhard"), ("alois", "Alois"), ("matthaus", "Matthäus"), ("ueli", "Ueli"),
    ("beat", "Beat"), ("urs", "Urs"), ("reto", "Reto"), ("roland", "Roland"), ("bruno", "Bruno"),
    ("wolf", "Wolf"), ("gunnar", "Gunnar"), ("ingo", "Ingo"), ("marius", "Marius"),
    ("tilman", "Tilman"), ("till", "Till"), ("timo", "Timo"), ("benedikt", "Benedikt"),
    ("clemens", "Clemens"), ("cornelius", "Cornelius"), ("valentin", "Valentin"),
    ("henri", "Henri"), ("mathis", "Mathis"), ("magnus", "Magnus"), ("hannes", "Hannes"),
    ("rudiger", "Rüdiger"), ("ursula", "Ursula"), ("gisela", "Gisela"), ("helga", "Helga"),
    ("brigitte", "Brigitte"), ("monika", "Monika"), ("renate", "Renate"), ("ingrid", "Ingrid"),
    ("karin", "Karin"), ("petra", "Petra"), ("sabine", "Sabine"), ("gabriele", "Gabriele"),
    ("birgit", "Birgit"), ("angelika", "Angelika"), ("heike", "Heike"), ("susanne", "Susanne"),
    ("silke", "Silke"), ("anja", "Anja"), ("katja", "Katja"), ("stefanie", "Stefanie"),
    ("martina", "Martina"), ("barbel", "Bärbel"), ("christa", "Christa"), ("erika", "Erika"),
    ("hannelore", "Hannelore"), ("ilse", "Ilse"), ("waltraud", "Waltraud"), ("elke", "Elke"),
    ("marianne", "Marianne"), ("margot", "Margot"), ("liselotte", "Liselotte"),
    ("gertrud", "Gertrud"), ("hildegard", "Hildegard"), ("irmgard", "Irmgard"),
    ("elfriede", "Elfriede"), ("kathe", "Käthe"), ("anneliese", "Anneliese"),
    ("rosemarie", "Rosemarie"), ("jutta", "Jutta"), ("ute", "Ute"), ("regina", "Regina"),
    ("cornelia", "Cornelia"), ("kerstin", "Kerstin"), ("katrin", "Katrin"), ("tanja", "Tanja"),
    ("nadine", "Nadine"), ("jana", "Jana"), ("lena", "Lena"), ("melanie", "Melanie"),
    ("franziska", "Franziska"), ("carolin", "Carolin"), ("johanna", "Johanna"), ("lea", "Lea"),
    ("leonie", "Leonie"), ("lina", "Lina"), ("clara", "Clara"), ("greta", "Greta"),
    ("frieda", "Frieda"), ("paula", "Paula"), ("lotta", "Lotta"), ("mara", "Mara"),
    ("merle", "Merle"), ("nele", "Nele"), ("svenja", "Svenja"), ("swantje", "Swantje"),
    ("lisbeth", "Lisbeth"), ("liesl", "Liesl"), ("resi", "Resi"), ("sigrid", "Sigrid"),
    ("gudrun", "Gudrun"), ("hedwig", "Hedwig"), ("else", "Else"), ("berta", "Berta"),
    ("annegret", "Annegret"), ("rita", "Rita"), ("dagmar", "Dagmar"), ("marlies", "Marlies"),
    ("beate", "Beate"), ("bettina", "Bettina"), ("antje", "Antje"), ("britta", "Britta"),
    ("imke", "Imke"), ("maike", "Maike"), ("wiebke", "Wiebke"), ("sonja", "Sonja"),
    ("ines", "Ines"), ("simone", "Simone"), ("daniela", "Daniela"), ("manuela", "Manuela"),
    ("alexandra", "Alexandra"), ("verena", "Verena"), ("theresa", "Theresa"),
    ("therese", "Therese"), ("magdalena", "Magdalena"), ("veronika", "Veronika"),
    ("katharina", "Katharina"), ("annika", "Annika"), ("jasmin", "Jasmin"), ("pia", "Pia"),
    ("miriam", "Miriam"), ("elena", "Elena"), ("amelie", "Amelie"), ("ronja", "Ronja"),
    ("luisa", "Luisa"), ("maja", "Maja"), ("selina", "Selina"), ("helene", "Helene"),
    ("marta", "Marta"), ("carla", "Carla"), ("heidi", "Heidi"), ("mirjam", "Mirjam"),
    ("fabienne", "Fabienne"), ("nadja", "Nadja"), ("michaela", "Michaela"), ("gerda", "Gerda"),
    ("hilde", "Hilde"), ("irene", "Irene"), ("lieselotte", "Lieselotte"), ("roswitha", "Roswitha"),
    ("tina", "Tina"), ("nicola", "Nicola"), ("corinna", "Corinna"), ("heidrun", "Heidrun"),
    ("sieglinde", "Sieglinde"), ("ottilie", "Ottilie"), ("luise", "Luise"), ("mareike", "Mareike"),
    ("carina", "Carina"), ("lisa-marie", "Lisa-Marie"), ("emely", "Emely"), ("mila", "Mila"),
    ("ilona", "Ilona"), ("karolin", "Karolin"), ("hans-peter", "Hans-Peter"),
    ("karl-heinz", "Karl-Heinz"), ("hans-jurgen", "Hans-Jürgen"), ("hans-joachim", "Hans-Joachim"),
    ("hans-georg", "Hans-Georg"), ("hans-dieter", "Hans-Dieter"), ("hans-werner", "Hans-Werner"),
    ("franz-josef", "Franz-Josef"), ("klaus-dieter", "Klaus-Dieter"),
    ("heinz-dieter", "Heinz-Dieter"), ("karl-josef", "Karl-Josef"), ("rolf-dieter", "Rolf-Dieter"),
    ("wolf-dieter", "Wolf-Dieter"), ("ernst-august", "Ernst-August"),
    ("hans-ulrich", "Hans-Ulrich"), ("hans-martin", "Hans-Martin"), ("karl-ludwig", "Karl-Ludwig"),
    ("jan-hendrik", "Jan-Hendrik"), ("anne-marie", "Anne-Marie"), ("annemarie", "Annemarie"),
    ("marie-luise", "Marie-Luise"), ("anna-lena", "Anna-Lena"), ("anna-maria", "Anna-Maria"),
    ("anne-kathrin", "Anne-Kathrin"), ("marie-christine", "Marie-Christine"),
    ("marie-theres", "Marie-Theres"), ("maria-elisabeth", "Maria-Elisabeth"),
    ("anne-katrin", "Anne-Katrin"), ("marie-therese", "Marie-Therese"), ("eva-maria", "Eva-Maria"),
    ("sophie-marie", "Sophie-Marie"), ("oma", "Oma"), ("opa", "Opa"), ("mama", "Mama"),
    ("papa", "Papa"), ("mutti", "Mutti"), ("vati", "Vati"), ("onkel", "Onkel"), ("tante", "Tante"),
]

# ASCII transliterations people type (juergen) and same-sounding spelling
# variants. Every target has a clip; no key is itself a clip slug.
NAME_ALIASES_MORE = {
  "baerbel": "barbel", "bjoern": "bjorn", "catharina": "katharina", "catrin": "katrin",
  "christof": "christoph", "claus": "klaus", "conrad": "konrad", "curt": "kurt",
  "dominik": "dominic", "guenter": "gunter", "guenther": "gunter", "gunther": "gunter",
  "hanna": "hannah", "hans-juergen": "hans-jurgen", "joerg": "jorg", "joern": "jorn",
  "juergen": "jurgen", "kaethe": "kathe", "karsten": "carsten", "katarina": "katharina",
  "kathrin": "katrin", "klara": "clara", "kristian": "christian", "kristof": "christoph",
  "lennard": "lennart", "lilli": "lily", "lilly": "lily", "marc": "mark", "markus": "marcus",
  "mathilda": "matilda", "matthaeus": "matthaus", "philip": "philipp", "phillip": "philipp",
  "ralf": "ralph", "ruediger": "rudiger", "sofie": "sophie", "sophia": "sofia", "torsten": "thorsten",
}


WORDS = {1:"One",2:"Two",3:"Three",4:"Four",5:"Five",6:"Six",7:"Seven",8:"Eight",9:"Nine",10:"Ten",
         11:"Eleven",12:"Twelve",13:"Thirteen",14:"Fourteen",15:"Fifteen",
         16:"Sixteen",17:"Seventeen",18:"Eighteen",19:"Nineteen",20:"Twenty"}
POINTS = {40:"Forty",50:"Fifty",60:"Sixty",70:"Seventy",80:"Eighty",90:"Ninety",100:"One hundred",
          110:"One hundred ten",120:"One hundred twenty",130:"One hundred thirty",140:"One hundred forty",
          150:"One hundred fifty",160:"One hundred sixty",170:"One hundred seventy",180:"One hundred eighty",
          190:"One hundred ninety",200:"Two hundred",210:"Two hundred ten",220:"Two hundred twenty"}

# --- Flavor tails (punchlines): tier -> kind -> variants -------------
# Three purpose-written characters. 1 Classic "The Pro": straight
# play-by-play. 2 Cheeky "The Larrikin" (rewritten 2026-12-10): dry
# Australian banter in sporting-commentary idiom (the ladder, the wooden
# spoon, clangers, home and hosed), strictly clean, no swearing. 3 Spicy
# "The Roast Comic" (R-rated, one expletive max per line, ships ONLY in
# the Trash Talk target via the AnnouncerSpicy folder).
# The 13+ apps get their own top tier instead: see TAILS_SAVAGE below.
# All lines are name-free and number-free; never target age, looks or
# intelligence. Punchlines are ten words or fewer; at most one ALL-CAPS
# word per line. A tail can play right after a name with no stat clip, so
# every line has to make sense on its own.
TAILS = {
 1: {
  "leadChange": ["A NEW leader at the table.", "The top spot changes hands.", "First place has a new owner.", "The lead just moved.", "That's a new name up top."],
  "nosedive": ["That one left a mark.", "A tough, tough round.", "That round is going to sting.", "Nobody saw that coming.", "The scoreboard felt that one."],
  "everybodyHit": ["EVERYBODY hit! What a round.", "A clean sweep. Everyone landed it.", "Not a single miss among them.", "A round for the record books.", "Every bid, right on the money."],
  "carnage": ["What a round. Almost nobody survived.", "The deck showed no mercy.", "A rough one for the whole table.", "Tough round, across the board.", "That round humbled everybody."],
  "tightRace": ["Neck and neck at the top.", "This one's coming down to the wire.", "Barely any daylight between them.", "Too close to call right now.", "A real battle at the top."],
  "kickoff": ["Shuffle up and deal. Let's play.", "Round one. Here we go.", "Fresh deck, fresh chances. Good luck.", "Let's get started, everybody.", "Cards are in the air."],
  "chasing": ["Right on the leader's heels.", "The chase is on.", "Within striking distance now.", "Keeping the pressure on.", "Closing the gap, round by round."],
  "trailing": ["Bringing up the rear, folks.", "Last place, for now.", "Room to grow, friend.", "The comeback starts now.", "Plenty of game left to find it."],
  "leading": ["Out in front and cruising.", "Top of the pile, folks.", "Setting the pace so far.", "The one to beat right now.", "Comfortably ahead of the field."],
  "reigningChamp": ["The reigning champion is at the table.", "Last game's winner is back.", "The defending champion has arrived.", "Back again, fresh off a win.", "The champion returns to the table."],
  "freshGame": ["A fresh scorepad. Anything can happen.", "New game, clean slate. Good luck, everyone.", "Everybody starts even tonight.", "A brand new scoreboard, zero to zero.", "Here we go again, folks."],
  "perfect": ["Still PERFECT. Not a single miss yet.", "Flawless. The bids just keep landing.", "A spotless record so far.", "Not one wrong call yet.", "Still hasn't put a foot wrong."],
  "hotStreak": ["On fire. Another bid, another hit.", "The streak continues. They don't miss.", "Locked in right now.", "Everything is landing for them.", "Bid after bid, right on target."],
  "coldStreak": ["The cold streak continues. Hang in there.", "Ice cold. Somebody grab a blanket.", "Another miss. The wheels are wobbling.", "The luck has got to turn soon.", "A rough patch. It happens to everyone."],
  "bigRound": ["BOOM. The round of the game.", "A massive round. Well earned.", "That's the biggest round yet.", "A monster round right there.", "That round will be hard to top."],
  "zeroSpecialist": ["Another perfect zero. An artist at work.", "Bid nothing, took nothing. Poetry, folks.", "Zero and zero, exactly as planned.", "A quiet kind of mastery, that.", "Doing absolutely nothing, beautifully."],
  "boldestBidder": ["The boldest bid at the table. No fear.", "Swinging big again.", "Betting on themselves, every single time.", "That's a confident bid right there.", "Not afraid to go big tonight."],
  "winner": ["That's the game. Take a bow.", "It's all over. What a performance.", "A win, clean and deserved.", "Game over. Well played.", "Ballgame. And a good one."],
  "lastPlace": ["Somebody had to come in last.", "Better luck next game, friend.", "Last place, but great company tonight.", "The comeback story starts here.", "Everybody's got an off night sometimes."],
 },
 2: {
  "leadChange": ["New leader. Top of the ladder, and insufferable already.", "There's been a coup. Nobody panic.", "The top spot's been pinched in broad daylight.", "New name up top. Enjoy it while it lasts, mate.", "Lead's changed hands. The old leader is filthy."],
  "nosedive": ["Oof. That's an absolute shocker.", "That round was a proper howler.", "The wheels have come right off, mate.", "Hit for six, straight over the fence.", "Somebody check on them. That was grim."],
  "everybodyHit": ["Everybody hit. Who are you people?", "A clean sweep. I'm calling a steward's inquiry.", "All hits. Suspiciously competent, the lot of you.", "Not one miss. Somebody's been practising.", "Everyone nailed it. I don't trust it."],
  "carnage": ["Carnage. An absolute dog's breakfast.", "What a shambles. Nobody's covered in glory there.", "The deck took no prisoners that round.", "Clangers everywhere. The whole table's had a shocker.", "Rough as guts, that round. Moving on."],
  "tightRace": ["Tight as a drum up top.", "Nothing in it. Somebody's about to crack.", "You couldn't slide a card between them.", "It's anyone's game, and they all know it.", "The leader can hear footsteps. Loud ones."],
  "kickoff": ["Righto. Shuffle up, let's see who cracks first.", "Round one. Best of luck. You'll need it.", "Cards are out. Let the excuses begin.", "Here we go. Try not to embarrass yourselves.", "Deal 'em up. No pressure, everyone's only watching."],
  "chasing": ["Breathing right down the leader's neck.", "Lurking, like a magpie in spring.", "Sitting in the box seat, waiting to pounce.", "Close enough to smell the lead.", "One good round from pinching the lot."],
  "trailing": ["Holding the wooden spoon, and holding it well.", "Bottom of the ladder. Lovely view of everyone's backs.", "Dead last. But the night is young, mate.", "Bringing up the rear, bless 'em.", "Somebody send a search party down there."],
  "leading": ["Top of the ladder, and doesn't everybody know it.", "Out in front. Daylight second.", "Leading, and getting a bit smug about it.", "In the box seat. For now.", "Cruising up top like they own the joint."],
  "reigningChamp": ["The champ's back, and hasn't it gone to their head.", "Reigning champion. Target firmly on the back.", "Last game's winner. Hasn't stopped mentioning it.", "The defending champ, strutting in like royalty.", "Title holder. Everyone here wants that scalp."],
  "freshGame": ["Fresh scorepad. Give it five minutes.", "New game. Everyone's a chance, technically.", "Clean slate. Old grudges still apply.", "All square. Enjoy the peace while it lasts.", "New game, same mob, same dodgy bids."],
  "perfect": ["Still perfect. Bit of a show-off, really.", "Hasn't missed yet. I want the sleeves checked.", "Flawless. It's getting on everyone's nerves.", "Still perfect. Somebody cut that tall poppy down.", "Not a foot wrong. Frankly, it's rude."],
  "hotStreak": ["On an absolute tear. You little ripper.", "Can't miss. Going off like a frog in a sock.", "Red hot. The rest of you, take notes.", "Another one. This is getting out of hand.", "Seeing the cards like beach balls right now."],
  "coldStreak": ["Another miss. Colder than a Canberra winter.", "Missed again. Couldn't win a chook raffle right now.", "The cards have gone on strike.", "Another miss. Somebody put the kettle on.", "Can't buy a bid at the moment."],
  "bigRound": ["What a round. You little beauty.", "A monster round. Bit greedy, honestly.", "Huge. Cleaned up like a seagull at a chip shop.", "That's a ripper of a round.", "Massive haul. Leave some for the rest of us."],
  "zeroSpecialist": ["Bid nothing, took nothing. Out for a duck, on purpose.", "Another zero. Doing nothing, and doing it beautifully.", "Zero again. Laziest points on the table.", "Called nothing, got nothing. Work smarter, hey.", "The zero merchant strikes again."],
  "boldestBidder": ["Big bid. Having a real crack, this one.", "Bidding like it's somebody else's scorecard.", "No fear whatsoever. No plan either.", "Huge bid. Bold as brass, mate.", "Bids big, asks questions later."],
  "winner": ["That's the game. Home and hosed.", "The winner. Too good on the night.", "Game over. You little ripper.", "It's all over. Somebody else can do the dishes.", "Winner. And never going to shut up about it."],
  "lastPlace": ["Wooden spoon. Wear it with pride.", "Dead last. Your shout, mate.", "Last place. You're on esky duty next time.", "Finished last. Lovely person, though. Apparently.", "Last. Somebody has to make the rest look good."],
 },
 3: {
  "leadChange": ["The throne just got jacked.", "New leader. The old one should be pissed.", "First place changed hands, no permission asked.", "Somebody stole the lead in broad daylight.", "First place has new, undeserving management."],
  "nosedive": ["Holy hell, what a faceplant.", "That round kicked their ass, clean.", "That was a collapse for the history books.", "Somebody call it, that score just died.", "That round did some real damage."],
  "everybodyHit": ["A perfect round. Somebody check the deck for a wire.", "Everybody hit. I'm genuinely shook.", "Not a single damn miss. Unreal.", "All hits. Somebody frisk this table.", "A clean sweep. Well, shit, look at that."],
  "carnage": ["Absolute carnage. Somebody get the mop.", "The deck committed straight up crimes that round.", "That round wrecked the entire table.", "Damn near everybody ate it that round.", "A bloodbath. Somebody light a candle."],
  "tightRace": ["Ass-clenchingly close at the top.", "This race is way too damn tight.", "Somebody's about to lose it up there.", "That gap is one bad bid wide.", "Too close for anybody's blood pressure."],
  "kickoff": ["Shuffle up. Let the chaos begin.", "Round one, baby. Let's go.", "Cards are out. Somebody's about to embarrass themselves.", "Let's see who chokes first.", "Deal it out and pray."],
  "chasing": ["Coming for blood.", "The leader is officially on notice.", "Closing fast with bad intentions.", "One good round from a hostile takeover.", "About to ruin somebody's whole night."],
  "trailing": ["Stone cold last. Get it together.", "Living underground, and somehow thriving.", "Dead last, and completely unbothered.", "That's not luck, that's a lifestyle.", "Last place. The floor is generously padded."],
  "leading": ["On top and rubbing it in.", "Running away with this thing.", "King of the mountain, for now.", "Sitting up there like they own the place.", "Leading like it's their birthright."],
  "reigningChamp": ["The champ's back, and the trash talk is earned.", "Reigning champion. Somebody knock them off already.", "Back to defend the throne, no fear.", "Last game's winner, here to run it back.", "Last year's champ, still looking hungry."],
  "freshGame": ["Fresh scorepad. Zero points, zero shits given.", "New game, same suspects, same bad decisions.", "Clean slate. Somebody's going to blow it fast.", "Everybody's tied. Enjoy it while it lasts.", "New battle. Forget whatever happened last time."],
  "perfect": ["Still perfect. You've got to be shitting me.", "Unreal. That can't be legal, honestly.", "Flawless. Check the sleeves, check the shoes.", "Still perfect. This is bullshit tier luck.", "Not one miss. Somebody's cheating, probably."],
  "hotStreak": ["On fire, and the table is officially screwed.", "Another one. Have mercy on this table.", "Hotter than the devil's kitchen right now.", "An absolute wrecking ball at the moment.", "They cannot be stopped, and it's getting rude."],
  "coldStreak": ["I've seen car crashes with better outcomes.", "The deck is just bullying them at this point.", "Someone tape off this crime scene.", "A cold streak straight from hell.", "How does that keep happening. How."],
  "bigRound": ["Holy shit, what a round.", "That's a whole-ass beatdown in one hand.", "That wasn't a round, that was a statement.", "Somebody just detonated the scoreboard.", "That round should be illegal, honestly."],
  "zeroSpecialist": ["Zero called, zero taken, zero shits given.", "Doing nothing and getting paid for it. Criminal.", "That's not luck, that's a damn art form.", "Bid zero, delivered zero, no notes.", "Zero effort. Somehow still winning at it."],
  "boldestBidder": ["That bid took balls of solid brass.", "Betting like a maniac with nothing to lose.", "That bid was an insult to everyone else's math.", "Bidding like rent is due tonight.", "The guts, the swagger, the inevitable crash."],
  "winner": ["It's over. And it wasn't even close.", "Champion. The rest of you got wrecked.", "Game over. That was a straight up beatdown.", "That's a win for the damn history books.", "It's over, and nobody's surprised."],
  "lastPlace": ["Dead. Ass. Last. Somebody drive them home.", "This is an intervention. We love you. But damn.", "Last place. My union won't let me elaborate.", "Dead last, and weirdly still smiling.", "Last place. It happens to the best of us."],
 },
}
# --- Savage: the 13+ top tier (2026-12-10) ----------------------------
# "The Sledger": the same Australian larrikin with the gloves off. Mild
# language only (bloody, bugger, arse, bastard, crap, hell, damn, piss)
# and harder roasts; never the two hard expletives, which stay in the 18+
# Spicy pack. Written to AnnouncerSavage/ under the SAME filenames as
# Spicy (tail_3_*, leadin_3_*): a target bundles one of the two folders,
# never both, so the app's tier 3 resolves to whichever pack it ships
# with. Kinds and variant counts must match tier 3 exactly (asserted in
# main) because both packs share one manifest.
TAILS_SAVAGE = {
  "leadChange": ["New leader. The old one's bloody filthy.", "Lead's been nicked. Absolute dog act.", "New boss up top. Same crap attitude, probably.", "Top spot stolen. No apology, no shame.", "New leader. About time someone ended that rubbish reign."],
  "nosedive": ["Bloody hell. What a trainwreck.", "Fell flat on their arse, that round.", "That was rubbish. Honestly, just rubbish.", "Stuffed it. Completely, spectacularly stuffed it.", "An absolute shocker. Burn the scorecard."],
  "everybodyHit": ["Everybody hit. Well, bugger me.", "Not a single miss. Who the hell are you people?", "A clean sweep. I'm bloody stunned.", "All hits. Somebody's cheating, and I respect it.", "Everyone nailed it. Don't get cocky, you fluked it."],
  "carnage": ["Bloody carnage. Somebody hose down the table.", "What a shambles. Piss-weak, the lot of you.", "The deck just kicked every arse at this table.", "A bloodbath. Not one of you covered in glory.", "Crap round, crap bids, crap everything."],
  "tightRace": ["Tight as hell up top.", "Nothing in it. Somebody's about to choke.", "Bugger all between them. Hold your nerve.", "Close enough to make a grown adult sweat.", "It's anyone's game. Try not to stuff it."],
  "kickoff": ["Righto. Let's see who stuffs it up first.", "Round one. Try not to be crap.", "Shuffle up. Somebody's getting embarrassed tonight.", "Cards are out. Bring your excuses, you'll need them.", "Here we go. No whinging, no mercy."],
  "chasing": ["Coming for the lead, the cheeky bastard.", "Right up the leader's backside.", "Close enough to ruin somebody's whole night.", "One good round from stealing the bloody lot.", "Circling like a shark off Bondi."],
  "trailing": ["Dead last. Bloody hopeless so far.", "Bottom of the ladder, and still digging.", "Last. Useful as a screen door on a submarine.", "The wooden spoon's got their name engraved already.", "Last place. Having an absolute mare."],
  "leading": ["Out in front. Smug bastard.", "Top of the ladder, and loving themselves sick.", "Leading. And bloody insufferable about it.", "First, daylight second. Rub it in, why don't you.", "Running the show, and don't they know it."],
  "reigningChamp": ["The champ's back. Somebody knock them off, please.", "Reigning champion. Hasn't shut up about it since.", "Defending the title. Everyone here wants your head.", "Last game's winner. Cocky as hell, too.", "The champ returns. Big head still fits through the door."],
  "freshGame": ["Fresh scorepad. Somebody's about to bugger it up.", "New game. Same mob, same rubbish bids.", "Clean slate. Enjoy it, it won't last.", "Everyone's level. Shortest bloody peace in history.", "New game. Old grudges, fresh ammunition."],
  "perfect": ["Still perfect. Lucky bastard.", "Hasn't missed. Check the sleeves, check the shoes.", "Flawless. And bloody annoying with it.", "Not one miss. Nobody's that good. Dodgy.", "Perfect so far. Don't worry, it'll end in tears."],
  "hotStreak": ["Can't miss. Absolute bloody weapon.", "On a tear. The rest of you are stuffed.", "Red hot. Somebody stop this bastard.", "Another one. Taking the piss now.", "On fire. Hotter than a servo pie."],
  "coldStreak": ["Another miss. Couldn't hit water from a boat.", "Missed again. Bloody hell, mate.", "Still missing. It's getting hard to watch.", "Another miss. Give the cards to somebody else.", "Missed again. Cold as a mother-in-law's kiss."],
  "bigRound": ["What a round. You bloody ripper.", "Huge. Greedy bastard took the lot.", "Massive. Kicked the table's arse, that hand.", "That round was a bloody mugging.", "Cleaned up. The rest of you got robbed blind."],
  "zeroSpecialist": ["Another zero. Does bugger all, still gets paid.", "Bid nothing, took nothing. Lazy and proud.", "Zero again. Sneaky bastard.", "Did absolutely nothing. Bloody genius.", "Another zero. Hiding in plain sight, the coward."],
  "boldestBidder": ["Massive bid. All guts, no bloody plan.", "Bidding like it's somebody else's money.", "Huge bid. Brave or reckless. Probably both.", "No fear, no shame, no chance.", "Big bid. Somebody loves themselves tonight."],
  "winner": ["That's the game. Too bloody good.", "Winner. The rest of you got flogged.", "Game over. You bloody beauty.", "It's done. An absolute flogging. Go home, everyone.", "Winner. And a pain in the arse about it."],
  "lastPlace": ["Dead last. A piss-weak effort, start to finish.", "Wooden spoon. Shove it somewhere safe.", "Finished last. Bugger. Your shout.", "Last place. Carried the whole table, backwards.", "Dead last. Don't quit your day job, mate."],
}
LEADINS_SAVAGE = {
  "leaderTotal": ["Bossing the table with...", "Top of the bloody ladder with...", "Lording it over you lot with..."],
  "leadGrew": ["Rubbing it in, the lead's out to...", "Taking the piss now, up by...", "No mercy, the gap's blown out to..."],
  "leadShrank": ["Sweating now, the lead's down to...", "Getting twitchy, only up by...", "The cushion's buggered, down to just..."],
  "leadNew": ["Nicks the lead, cheeky bugger, with...", "Kicks the door in with...", "Shoves the old leader aside with..."],
  "chase": ["Right up their backside,", "Coming for the throne,", "Sniffing around in second,"],
  "bottomDeeper": ["Still digging, poor bastard, down to...", "Going backwards, now on...", "Circling the drain at..."],
  "bottomClimb": ["Back from the dead at...", "Finally pulls a finger out, up to...", "Drags their arse back up to..."],
  "bigRound": ["Goes absolutely bananas for...", "Mugs the whole table for...", "Helps themselves to a bloody..."],
  "nosedive": ["Stuffs it completely, dropping...", "Falls on their arse, losing...", "Flushes a painful..."],
  "tiedAt": ["Nothing splits the buggers at...", "Deadlocked, and hating it, at...", "Stuck with each other at..."],
  "mover": ["Charging up the ladder, up...", "Big mover, cheeky sod, up...", "Making a proper run, up..."],
  "winnerBy": ["Flogs the lot of you by...", "Smashes the table by...", "Rolls the whole field by..."],
  "leadStatic": ["Still up top. Still a smug bastard.", "No change up top. Weak chasing, honestly.", "Still leading. Somebody bloody do something."],
  "bottomStatic": ["Still dead last. It's a lifestyle now.", "Still on the bottom. Bugger all progress.", "Last again. Getting comfy down there."],
  "earlyGame": ["Early days. Pull your heads in.", "Long way to go. Nobody's won a damn thing.", "Too early for that attitude, mate."],
  "lateGame": ["Business end. Time to pull your finger out.", "Running out of rounds. Panic accordingly.", "Getting late. Hold your nerve, or don't."],
}

def tts(voice_id, text, path):
    body = json.dumps({
        "text": text, "model_id": MODEL,
        "voice_settings": {"stability": 0.35, "similarity_boost": 0.75, "style": 0.65},
    }).encode()
    req = urllib.request.Request(
        f"https://api.elevenlabs.io/v1/text-to-speech/{voice_id}?output_format=mp3_44100_128",
        data=body, headers={"xi-api-key": API_KEY, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        data = resp.read()
    if not data.startswith(b"ID3") and data[:1] != b"\xff":
        raise RuntimeError(f"non-audio response: {data[:120]!r}")
    with open(path, "wb") as f:
        f.write(data)

# --- Score-grammar clips (2026-07-11): the announcer says the numbers ---
# Grammar: NAME! + [lead-in ending mid-sentence] + [number burst].
# e.g. "KELLY!" + "Stretching the lead to..." + "One-eighty!"
# Numbers are sports-caster style ("one-eighty", never "one hundred eighty").
# Wizard scores/gaps/deltas are always multiples of 10.

def caster(n):
    """Sports-caster spelling of a (multiple-of-10) score: 90 -> 'Ninety',
    180 -> 'One-eighty', 200 -> 'Two hundred', -30 -> 'Minus thirty'."""
    if n < 0:
        return "Minus " + caster(-n).lower()
    if n == 0:
        return "Zero"
    tens = {10: "Ten", 20: "Twenty", 30: "Thirty", 40: "Forty", 50: "Fifty",
            60: "Sixty", 70: "Seventy", 80: "Eighty", 90: "Ninety"}
    if n < 100:
        return tens[n]
    hundreds = {100: "One", 200: "Two", 300: "Three"}
    if n % 100 == 0:
        return f"{hundreds[n]} hundred"
    return f"{hundreds[n - n % 100]}-{tens[n % 100].lower()}"

# num_<n> / num_m<n>: bare terminal numbers — totals, gaps, deltas.
NUM_RANGE = list(range(-100, 0, 10)) + list(range(0, 310, 10))
# back_<n>: "<N> back!" — margins behind the leader, complete phrase.
BACK_RANGE = list(range(10, 160, 10))
# ontop_<n>: consecutive rounds leading. basement_<n>: "since round N".
ONTOP_RANGE = list(range(2, 11))
BASEMENT_RANGE = list(range(2, 15))
# round_<n>: the rundown's opening stamp ("Round seven."), period not bang
# — it's orientation, not hype. 25 covers Oh Hell's longest up-and-down
# schedule; Wizard tops out at 20.
ROUND_RANGE = list(range(1, 26))

# --- Integer clip family (2026-07-19): Oh Hell scores move in 1s, not --
# 10s, so the tens-only `caster()` family above can't cover them. Same
# grammar (NAME! + lead-in + number burst / "<N> back!"), just a
# ones-granularity number library alongside the existing tens one, in the
# SAME shared clip folder (both apps bundle it; `GameVariant.
# announcerUsesTensClips` picks which family Announcer.swift reads from).
INT_TENS = {20: "Twenty", 30: "Thirty", 40: "Forty", 50: "Fifty", 60: "Sixty",
            70: "Seventy", 80: "Eighty", 90: "Ninety"}

def caster_int(n):
    """Natural word spelling of an integer score (0...160), NOT tens-only:
    0 'Zero'; 1-20 word names ('Seven', 'Thirteen'); 21-99 hyphenated
    ('Twenty-three', 'Ninety-nine'); 100 'One hundred'; 101-109
    'One-oh-<d>' ('One-oh-five'); 110-160 caster reads built by recursing
    on the last two digits ('One-ten', 'One-eleven', 'One-twenty-three')."""
    if n == 0:
        return "Zero"
    if n <= 20:
        return WORDS[n]
    if n < 100:
        tens_digit = (n // 10) * 10
        remainder = n % 10
        if remainder == 0:
            return INT_TENS[tens_digit]
        return f"{INT_TENS[tens_digit]}-{WORDS[remainder].lower()}"
    if n == 100:
        return "One hundred"
    if n <= 109:
        return f"One-oh-{WORDS[n - 100].lower()}"
    if n <= 160:
        return f"One-{caster_int(n - 100).lower()}"
    raise ValueError(f"caster_int out of range: {n}")

# num1_<n>: bare terminal integer numbers, natural delivery (no shouted
# emphasis set — Justin wants natural as the default for these).
INT_RANGE = list(range(0, 161))
# back1_<n>: "<N> back!" — integer margins behind the leader.
BACK1_RANGE = list(range(1, 41))

# Lead-ins keyed by LISTENER TIER (1 Classic, 2 Fun, 3 Spicy). Tier 3
# ships only in the Trash Talk target (AnnouncerSpicy folder). Kinds
# ending "..." or "," hand off to a number burst (chase pairs with
# back_<n>, all others with num); complete-sentence kinds (leadStatic,
# bottomStatic, earlyGame, lateGame) take no number. Number semantics
# per kind are unchanged:
#   leaderTotal/leadNew -> leader's total; leadGrew/leadShrank -> the gap;
#   chase -> margin behind; bottomDeeper/bottomClimb -> bottom's total;
#   bigRound/mover -> points gained; nosedive -> points lost (positive);
#   tiedAt -> the shared total; winnerBy -> final margin.
LEADINS = {
 1: {
  "leaderTotal": ["Leads with...", "On top with...", "Out in front with..."],
  "leadGrew": ["Stretching the lead to...", "Pulling further ahead at...", "Widens the gap to..."],
  "leadShrank": ["Down to just...", "The lead shrinks to...", "Cushion now down to..."],
  "leadNew": ["Takes the lead with...", "Now on top with...", "New leader, at..."],
  "chase": ["Second place,", "Right behind the leader,", "Close on their heels,"],
  "bottomDeeper": ["Slides to the bottom at...", "Falls further, now at...", "Last place, down to..."],
  "bottomClimb": ["Climbing out, now at...", "The comeback begins, up to...", "Finding their footing at..."],
  "bigRound": ["Banks a massive...", "Goes off for...", "Cashes in for..."],
  "nosedive": ["Drops...", "Gives back...", "Loses a painful..."],
  "tiedAt": ["Tied at...", "Deadlocked at...", "Dead even at..."],
  "mover": ["Round's big mover, up...", "Biggest gain this round, up...", "Jumping the most, up..."],
  "winnerBy": ["Wins it by...", "Takes the game by...", "Closes it out by..."],
  "leadStatic": ["Still on top. Steady as ever.", "No movement at the top this round.", "No challengers in sight."],
  "bottomStatic": ["Holding steady at the bottom.", "Still finding their footing down there.", "Last place hasn't budged this round."],
  "earlyGame": ["Early days. Plenty of game left.", "It's early, folks. Anything can happen.", "So much game still to play."],
  "lateGame": ["It's getting late. Every trick counts now.", "The finish line is in sight.", "Down to the final few rounds."],
 },
 2: {
  "leaderTotal": ["Top of the ladder with...", "Sitting pretty on...", "Out in front with..."],
  "leadGrew": ["Stretching it out to...", "Rubbing it in, lead's now...", "The gap's blown out to..."],
  "leadShrank": ["Getting nervous, lead's down to...", "The buffer's shrunk to...", "Hanging on by just..."],
  "leadNew": ["Pinches the lead with...", "Barges into first with...", "New leader, cheeky as you like, with..."],
  "chase": ["Hot on their heels,", "Giving chase,", "Lurking in second,"],
  "bottomDeeper": ["Digging a bigger hole at...", "Sliding further, now on...", "Deep in wooden spoon country at..."],
  "bottomClimb": ["Signs of life, up to...", "Climbing off the canvas at...", "Having a crack, back up to..."],
  "bigRound": ["Cleans up with...", "Helps themselves to...", "Pockets a tidy..."],
  "nosedive": ["Has a shocker, dropping...", "Coughs up...", "Kindly hands back..."],
  "tiedAt": ["All square at...", "Locked together on...", "Can't be split at..."],
  "mover": ["Big mover, up...", "On the charge, up...", "Flying up the ladder, up..."],
  "winnerBy": ["Wins it in a canter by...", "Home and hosed by...", "Takes the lot by..."],
  "leadStatic": ["Still up top. Getting comfy.", "No change at the top. Somebody have a go.", "Still leading. Still smug."],
  "bottomStatic": ["Still last. Loyal to the wooden spoon.", "No movement down the bottom, sadly.", "Still propping up the ladder."],
  "earlyGame": ["Early days. Nobody get ahead of themselves.", "Long way to go. Settle down.", "Too early to be mouthing off."],
  "lateGame": ["Business end now. No more mucking about.", "Not long to go. Every trick's a big one.", "Running out of rounds, people."],
 },
 3: {
  "leaderTotal": ["Lording over the table with...", "Perched on a damn...", "Owning this table with..."],
  "leadGrew": ["Piling on, gap now...", "Showing no mercy, up by...", "Twisting the knife at..."],
  "leadShrank": ["Sweating bullets, down to...", "One bad round from just...", "Margin's looking shaky at..."],
  "leadNew": ["Grabs the damn throne at...", "Kicks the door in at...", "Jacks the lead at..."],
  "chase": ["Coming for the crown,", "Closing in fast,", "Stalking the leader,"],
  "bottomDeeper": ["Digging toward the core at...", "Dead ass last at...", "Sinking, now down to..."],
  "bottomClimb": ["The dead have risen at...", "Clawing out of hell at...", "Back from the grave at..."],
  "bigRound": ["Goes nuclear for...", "Smashes the table for...", "Blows the roof off for..."],
  "nosedive": ["Absolutely eats it, down...", "Flushes...", "Bleeds out a nasty..."],
  "tiedAt": ["In a damn stalemate at...", "Neck and neck at...", "Tied up, and tense, at..."],
  "mover": ["On a heater, up...", "Rocketing up the standings, up...", "Making a run, up..."],
  "winnerBy": ["Wrecks the field by...", "Takes it by a disgusting...", "Runs away with it by..."],
  "leadStatic": ["Still on top, living there rent free.", "Parked on that lead like they own it.", "Nobody's come close to that lead yet."],
  "bottomStatic": ["Still dead last. It's a lifestyle now.", "That last-place throne isn't going anywhere.", "Still down there, weirdly at peace with it."],
  "earlyGame": ["Nobody crown anybody. It's still damn early.", "Early lead. Big deal. Prove it.", "Way too soon for that attitude."],
  "lateGame": ["It's late, and the knives are out.", "Panic o'clock, people. The runway is short.", "Down to the wire, and it's ugly."],
 },
}
def num_slug(n):
    return f"m{-n}" if n < 0 else str(n)

def jobs_for_voice():
    jobs = []  # (filename, spoken text) — generation order = priority order
    for slug, spoken in FAMILY:
        jobs.append((f"name_{slug}.mp3", f"{spoken}!"))
    for n in range(2, 21):
        jobs.append((f"inarow_{n}.mp3", f"{WORDS[n]} in a row!"))
    for n in range(3, 21):
        jobs.append((f"perfect_{n}.mp3", f"{WORDS[n]} for {WORDS[n].lower()} — PERFECT!"))
    for pts, word in POINTS.items():
        jobs.append((f"points_{pts}.mp3", f"{word} points!"))
    for n in range(3, 11):
        jobs.append((f"zeros_{n}.mp3", f"{WORDS[n]} perfect zeros!"))
    for style, kinds in TAILS.items():
        for kind, variants in kinds.items():
            for i, line in enumerate(variants):
                jobs.append((f"tail_{style}_{kind}_{i}.mp3", line))
    # Numbers land after the lead-in's dramatic pause. Default delivery is
    # NATURAL ("One-eighty!"); the all-caps `numx_`/`backx_` variants are a
    # SHOUTED emphasis set the announcer reserves for big moments (lead
    # change, monster round, winning margin) — Justin wants a mix, not a
    # constant yell.
    for n in NUM_RANGE:
        jobs.append((f"num_{num_slug(n)}.mp3", f"{caster(n)}!"))
        jobs.append((f"numx_{num_slug(n)}.mp3", f"{caster(n).upper()}!"))
    for n in BACK_RANGE:
        jobs.append((f"back_{n}.mp3", f"{caster(n)} back!"))
        jobs.append((f"backx_{n}.mp3", f"{caster(n).upper()} BACK!"))
    # Integer family (Oh Hell, ones granularity) — natural delivery only,
    # no shouted variant.
    for n in INT_RANGE:
        jobs.append((f"num1_{n}.mp3", f"{caster_int(n)}!"))
    for n in BACK1_RANGE:
        jobs.append((f"back1_{n}.mp3", f"{caster_int(n)} back!"))
    for n in ONTOP_RANGE:
        jobs.append((f"ontop_{n}.mp3", f"{WORDS[n]} straight rounds on top!"))
    for n in BASEMENT_RANGE:
        jobs.append((f"basement_{n}.mp3", f"In the basement since round {WORDS[n].lower()}!"))
    for n in ROUND_RANGE:
        jobs.append((f"round_{n}.mp3", f"Round {caster_int(n).lower()}."))
    for tier, kinds in LEADINS.items():
        for kind, variants in kinds.items():
            for i, line in enumerate(variants):
                jobs.append((f"leadin_{tier}_{kind}_{i}.mp3", line))
    for slug, spoken in COMMON:
        jobs.append((f"name_{slug}.mp3", f"{spoken}!"))
    # App Store expansion names last: lowest priority in a resumable run.
    for slug, spoken in EXPANSION:
        jobs.append((f"name_{slug}.mp3", f"{spoken}!"))
    # Launch coverage (English + German), generated last of all.
    for slug, spoken in ENGLISH_MORE + GERMAN_NAMES:
        jobs.append((f"name_{slug}.mp3", f"{spoken}!"))
    return jobs

def savage_jobs():
    """The 13+ top tier's clips, named exactly like Spicy's."""
    jobs = []
    for kind, variants in TAILS_SAVAGE.items():
        for i, line in enumerate(variants):
            jobs.append((f"tail_3_{kind}_{i}.mp3", line))
    for kind, variants in LEADINS_SAVAGE.items():
        for i, line in enumerate(variants):
            jobs.append((f"leadin_3_{kind}_{i}.mp3", line))
    return jobs

def main():
    # Savage and Spicy share one manifest, so their shapes must agree.
    assert {k: len(v) for k, v in TAILS_SAVAGE.items()} == {k: len(v) for k, v in TAILS[3].items()}
    assert {k: len(v) for k, v in LEADINS_SAVAGE.items()} == {k: len(v) for k, v in LEADINS[3].items()}
    all_names = FAMILY + COMMON + EXPANSION + ENGLISH_MORE + GERMAN_NAMES
    slugs = [s for s, _ in all_names]
    assert len(slugs) == len(set(slugs)), "duplicate name slug"
    aliases = {"nicky": "nikki", "may": "mae", "cammy": "cami", "cammie": "cami", "nanna": "nana", "jeffrey": "jeffery",
               **EXPANSION_ALIASES, **NAME_ALIASES_MORE}
    assert not set(aliases) & set(slugs), "alias key equals a name slug"
    assert all(v in set(slugs) for v in aliases.values()), "alias points at a slug with no clip"
    manifest = {"voices": list(VOICES), "styles": {str(s): {k: len(v) for k, v in kinds.items()} for s, kinds in TAILS.items()},
                "names": slugs,
                "aliases": aliases,
                "inarow": [2, 20], "perfect": [3, 20], "points": [40, 220], "zeros": [3, 10],
                "num": [NUM_RANGE[0], NUM_RANGE[-1]], "back": [BACK_RANGE[0], BACK_RANGE[-1]],
                "num1": [INT_RANGE[0], INT_RANGE[-1]], "back1": [BACK1_RANGE[0], BACK1_RANGE[-1]],
                "ontop": [ONTOP_RANGE[0], ONTOP_RANGE[-1]], "basement": [BASEMENT_RANGE[0], BASEMENT_RANGE[-1]],
                "round": [ROUND_RANGE[0], ROUND_RANGE[-1]],
                "leadins": {str(t): {k: len(v) for k, v in kinds.items()} for t, kinds in LEADINS.items()}}
    # Staged runs mirror the repo layout under STAGE and never write into it.
    if STAGE:
        out_root = os.path.join(STAGE, "Announcer")
        out_spicy = os.path.join(STAGE, "AnnouncerSpicy")
        out_savage = os.path.join(STAGE, "AnnouncerSavage")
    else:
        out_root, out_spicy, out_savage = OUT_ROOT, OUT_SPICY, OUT_SAVAGE
    if not DRY_RUN:
        os.makedirs(out_root, exist_ok=True)
        with open(os.path.join(out_root, "manifest.json"), "w") as f:
            json.dump(manifest, f, indent=1)

    def exists_ok(path):
        return os.path.exists(path) and os.path.getsize(path) > 1000

    done = skipped = failed = 0
    dry_counts = {}  # folder name -> [clips, characters]
    for vname, vid in VOICES.items():
        vdir = os.path.join(OUT_ROOT, vname)
        # Tier-3 clips route to the spicy folder by filename: only the
        # TrashTalkKeeper target bundles AnnouncerSpicy.
        sdir = os.path.join(OUT_SPICY, vname)
        # The 13+ Savage pack: same tier-3 filenames, its own folder.
        gdir = os.path.join(OUT_SAVAGE, vname)
        # (folder name, repo dir, file, text)
        plan = [(("AnnouncerSpicy", sdir) if fname.startswith(("tail_3_", "leadin_3_")) else ("Announcer", vdir)) + (fname, text)
                for fname, text in jobs_for_voice()]
        plan += [("AnnouncerSavage", gdir, fname, text) for fname, text in savage_jobs()]
        for folder, repodir, fname, text in plan:
            forced = fname.startswith(FORCE) if FORCE else False
            if STAGE:
                needs = forced or not exists_ok(os.path.join(repodir, fname))
                outdir = os.path.join(STAGE, folder, vname)
                path = os.path.join(outdir, fname)
                skip = not needs or exists_ok(path)
            else:
                outdir = repodir
                path = os.path.join(outdir, fname)
                skip = exists_ok(path) and not forced
            if skip:
                skipped += 1
                continue
            if DRY_RUN:
                c = dry_counts.setdefault(folder, [0, 0])
                c[0] += 1
                c[1] += len(text)
                continue
            os.makedirs(outdir, exist_ok=True)
            for attempt in (1, 2):
                try:
                    tts(vid, text, path)
                    done += 1
                    break
                except Exception as e:
                    if attempt == 2:
                        failed += 1
                        print(f"FAIL {vname}/{fname}: {e}", flush=True)
                    else:
                        time.sleep(3)
            if done and done % 25 == 0:
                print(f"progress: {done} generated ({vname})", flush=True)
            time.sleep(0.35)  # gentle on rate limits
    if DRY_RUN:
        for folder in ("Announcer", "AnnouncerSpicy", "AnnouncerSavage"):
            n, ch = dry_counts.get(folder, [0, 0])
            print(f"{folder}: {n} clips, {ch} characters")
        print(f"TOTAL: {sum(c[0] for c in dry_counts.values())} clips, {sum(c[1] for c in dry_counts.values())} characters")
        return
    print(f"DONE: {done} generated, {skipped} skipped, {failed} failed", flush=True)

if __name__ == "__main__":
    main()
