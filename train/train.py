# AAA - Z80 natural-language command + small-talk model
# 1) make English training sentences  2) train tiny net with 2-bit weights
# 3) check integer (Z80-exact) inference  4) write model.inc for sjasmplus
import random, sys
import torch, torch.nn as nn

CLASSES = ["LIST", "FIND", "SHOW", "COPY", "RENAME", "ERASE", "MOVE", "RUN", "HELP", "QUIT", "UNKNOWN", "CLEAR"]
NB, NH = 1024, 64           # buckets, hidden units
HMAX = 127

# ---------------------------------------------------------------- features (must match Z80)
rt = random.Random(1234)
TA = [rt.randrange(65536) for _ in range(32)]
TB = [rt.randrange(65536) for _ in range(32)]
TC = [rt.randrange(65536) for _ in range(32)]
TD = [rt.randrange(65536) for _ in range(32)]

def codes(s):
    out = []
    for ch in s.upper():
        if 'A' <= ch <= 'Z': c = ord(ch) - 64
        elif '0' <= ch <= '9': c = 27
        elif ch == '.': c = 28
        elif ch in '*?': c = 29
        elif ch == ':': c = 30
        elif ch == '=': c = 31
        elif ch == "'": continue
        else: c = 0
        if c == 0 and (not out or out[-1] == 0): continue
        out.append(c)
    while out and out[-1] == 0: out.pop()
    return [0] + out + [0]

def feats(s):
    p = codes(s); f = []
    for i in range(len(p) - 2):
        f.append((TA[p[i]] ^ TB[p[i+1]] ^ TC[p[i+2]]) & (NB - 1))
    h = 0
    for c in p[1:]:
        if c == 0:
            if h: f.append(h & (NB - 1))
            h = 0
        else:
            h = (((h << 3) | (h >> 13)) & 0xFFFF) ^ TD[c]
    return f

# ---------------------------------------------------------------- sentence generator
R = random.Random(7)
SYL = ["star", "trek", "let", "ter", "note", "game", "bas", "data", "mon", "hello", "test", "work", "school",
       "list", "calc", "draw", "music", "song", "poem", "story", "plan", "money", "diary", "chess", "maze",
       "photo", "map", "zork", "rogue", "tetra", "wump", "us", "fly", "car", "boat", "pi", "math", "word",
       "info", "read", "me", "old", "new", "bak", "temp", "ab", "xy", "q", "z", "pro", "gram", "doc", "rep",
       "ort", "home", "lab", "eng", "kor", "rus", "duck", "red", "blue", "box", "art", "mid", "file"]
EXT = ["TXT", "BAS", "COM", "DOC", "DAT", "BAK", "ASM", "SUB", "MAC", "LIB", "PRN", "HEX", "$$$", "Z80", "MID"]

def fname(ext=None, allow_noext=True):
    n = "".join(R.choice(SYL) for _ in range(R.randint(1, 3)))[:8]
    if R.random() < 0.15: n = n[:R.randint(1, len(n))] + str(R.randint(0, 99))
    n = n[:8]
    e = ext or R.choice(EXT)
    s = n if (allow_noext and R.random() < 0.3) else n + "." + e
    if R.random() < 0.15: s = R.choice("ab") + ":" + s
    return s if R.random() < 0.5 else s.lower()

def drive():
    d = R.choice("abcd")
    return R.choice([d, d + ":", "drive " + d, "disk " + d, "the " + d + " drive", "the " + d + " disk",
                     "disk " + d + ":", "drive " + d + ":", d.upper() + ":", "floppy " + d, "the other disk"])

def pattern():
    return R.choice(["all text files", "*.txt", "the basic programs", "every .bak file", "everything", "all files",
                     "my documents", "the old backups", "*.bas", "all the games", "*.*", "my letters", "the notes",
                     "every program", "all the .com files", "the text files", "these files", "my stuff",
                     "the temp files", "all data files", fname(), fname(), fname(), fname() + " and " + fname(),
                     R.choice(SYL) + "*.*", "*." + R.choice(EXT).lower()])

def F(): return fname()
def P(): return pattern() if R.random() < 0.4 else fname()
def G(): return R.choice([fname(R.choice(["COM", "BAS"])), R.choice(SYL) + R.choice(SYL), R.choice(SYL),
                          "mbasic", "the game", "star trek", "basic", "the editor", "wordstar", "zork", "chess",
                          "the " + R.choice(SYL) + " game", "my program", "the calculator"])

T = {
"LIST": ["list {d}", "list it", "what's there", "show me the list", "list the files on {d}", "what files are there", "let me see the directory", "what's on it", "show the disk", "dir *.*", "list them", "what files are here", "what have i got on {d}", "what is in the directory", "show everything", "show all the files on {d}", "list all files on {d}", "what's on the other disk", "browse {d}", "peek at {d}", "list {d}", "what's on {d}", "what is on {d}", "show me the files on {d}", "what files do i have",
         "dir", "dir {d}", "directory of {d}", "show the directory", "list all {p}", "show my files", "list files",
         "list the files", "what do i have on {d}", "catalog {d}", "ls", "show me what's on {d}",
         "which files are on {d}", "how many files are there", "what files are on {d}", "list everything",
         "show all files", "files", "what's on this disk", "look at {d}", "show me {d}", "list {p} on {d}",
         "what's in {d}", "show the files", "give me a list of files", "list my files on {d}", "check {d}",
         "what is stored on {d}", "contents of {d}", "show disk contents", "list my stuff", "what have i got",
         "show me everything on {d}", "list the disk", "files on {d}", "let me see the files on {d}"],
"FIND": ["find it", "where is it", "where are they", "find them", "can you find {f}", "is there a file called {f}", "where's my {f}", "search for files like {f}", "which disk has my {f}", "where did i save {f}", "look for {f} on all disks", "do i have {f}", "is {f} here", "have i got {f} somewhere", "find {f}", "where is {f}", "search for {f}", "look for {p}", "locate {f}", "which disk has {f}",
         "do i have a file called {f}", "where did i put {f}", "is there a {f} anywhere", "find {p}",
         "search {f}", "where's {f}", "i can't find {f}", "hunt for {f}", "find the file {f}",
         "which drive is {f} on", "track down {f}", "where are {p}", "find all {p}", "search the disks for {f}",
         "is {f} on any disk", "find files named {f}", "look up {f}", "where can i find {f}",
         "i lost {f}", "where did {f} go", "search everywhere for {p}", "which disk is {f} on"],
"SHOW": ["open the {f}", "read the {f}", "show the {f}", "open my {f}", "show it", "show it to me", "read it", "type it", "open it", "display it", "let me see it", "what does it say", "show me that file", "read it to me", "print it", "view it", "show me {f} please", "what's written in {f}", "open {f} and show me", "read out {f}", "show the {f} file", "let me read {f}", "show {f}", "type {f}", "print {f} on the screen", "display {f}", "read {f}", "let me see {f}",
         "open {f}", "what does {f} say", "view {f}", "cat {f}", "show me {f}", "read me {f}",
         "show the contents of {f}", "what's inside {f}", "put {f} on the screen", "type out {f}",
         "display the file {f}", "read the file {f}", "show me what {f} says", "list the contents of {f}",
         "i want to read {f}", "open up {f}", "dump {f} to the screen", "print out {f}", "look inside {f}",
         "show text of {f}", "what is in {f}", "view the file {f}"],
"COPY": ["copy it", "copy that", "copy those", "copy it to {d}", "copy them over to {d}", "back it up", "back them up to {d}", "make a copy", "copy all files on {d} to {d2}", "copy everything on {d} to {d2}", "copy the whole disk to {d}", "duplicate it", "make a copy of it on {d}", "can you copy {p} to {d}", "copy {p} over", "backup {f} to {d}", "copy {p} to {d}", "make a copy of {f} on {d}", "duplicate {f}", "back up {p} to {d}",
         "put a copy of {f} on {d}", "copy {f} as {f2}", "clone {f}", "save a copy of {f} to {d}",
         "pip {d}={f}", "copy {f} to {f2}", "copy {p}", "backup {p}", "make a backup of {p}",
         "copy {p} from {d} to {d2}", "duplicate {f} as {f2}", "copy {f} over to {d}", "cp {f} {d}",
         "make another copy of {f}", "copy {p} onto {d}", "keep a copy of {f} on {d}", "back up everything",
         "copy everything to {d}", "make a spare copy of {f}", "copy all {p} to {d}", "copy {f} into {d}",
         "write a copy of {f} to {d}", "make {f2} a copy of {f}", "copy it to {d}", "copy them to {d}"],
"RENAME": ["rename it", "rename it as {f2}", "call it {f2}", "change its name to {f2}", "give it a new name", "rename that file", "rename {f} please", "let's call {f} {f2}", "change the file name {f} to {f2}", "name it {f2}", "rename {f} to {f2}", "call {f} {f2}", "change the name of {f} to {f2}", "change {f} to {f2}",
           "name {f} as {f2}", "ren {f2}={f}", "rename {f} as {f2}", "give {f} the name {f2}",
           "rename {f}", "i want to rename {f} to {f2}", "change name of {f} to {f2}", "retitle {f} {f2}",
           "call {f} {f2} instead", "make the name of {f} {f2}", "{f} should be called {f2}",
           "rename the file {f} to {f2}", "switch the name of {f} to {f2}", "ren {f} {f2}",
           "relabel {f} as {f2}", "let {f} be named {f2}", "rename it to {f2}", "new name for {f} is {f2}"],
"ERASE": ["erase it", "remove it", "get rid of it", "get rid of them", "throw it away", "trash it", "erase all files on {d}", "delete all files on {d}", "delete everything on {d}", "wipe {d}", "clear {d}", "erase all the files", "delete all files", "remove everything from {d}", "empty {d}", "clean {d}", "kill all {p}", "erase that file", "delete those", "remove those files", "delete {f}", "erase {p}", "remove {f}", "get rid of {p}", "throw away {f}", "trash {f}",
          "wipe {p} from {d}", "kill {f}", "clean up {p}", "i don't need {f} anymore", "era {f}", "del {f}",
          "rm {f}", "delete {p} on {d}", "erase all {p}", "remove {p} from {d}", "throw out {p}",
          "get rid of {f}", "delete the file {f}", "destroy {f}", "wipe out {p}", "erase everything on {d}",
          "remove all {p}", "bin {f}", "dump {f} in the trash", "scrap {f}", "zap {f}", "delete it",
          "delete them", "erase {f} please", "clear out {p}", "discard {f}"],
"MOVE": ["move it", "move that", "move those", "move them over to {d}", "move it over to {d}", "move all files on {d} to {d2}", "move everything to {d}", "move everything from {d} to {d2}", "transfer it to {d}", "put it on {d}", "put them on {d}", "take it to {d}", "send it to {d}", "move {p} to {d}", "transfer {p} to {d}", "put {f} on {d}", "relocate {f} to {d}",
         "send {f} over to {d}", "take {f} from {d} to {d2}", "shift {f} to {d}", "mv {f} {d}",
         "move {f} over to {d}", "carry {p} to {d}", "move all {p} to {d}", "move {p} from {d} to {d2}",
         "move {f} onto {d}", "transfer {f} over to {d}", "bring {f} to {d}", "move {f}",
         "put {p} onto {d} and remove the old ones", "move it to {d}", "move them to {d}",
         "migrate {p} to {d}", "move {f} into {d}", "send {p} to {d}", "take {p} over to {d}",
         "move {p} off {d}"],
"RUN": ["run that", "play it", "launch it", "start that program", "open the game {g}", "run that game", "i wanna play {g}", "lets run {g}", "can you start {g}", "please run {g}", "execute it", "boot up {g}", "play a game of {g}", "run {g} now", "run {g}", "start {g}", "launch {g}", "play {g}", "execute {g}", "open the {g} program", "load {g}",
        "fire up {g}", "i want to play {g}", "let's play {g}", "go {g}", "run the program {g}",
        "start up {g}", "boot {g}", "can i play {g}", "begin {g}", "run {g} for me", "start the game {g}",
        "launch the program {g}", "use {g}", "open {g} program", "play the game {g}", "kick off {g}",
        "i want to use {g}", "run it", "start it", "get {g} going"],
"HELP": ["what can i type", "show help", "help please", "give me help", "how does this program work", "what is this", "tell me what you can do", "what are the commands", "how to use", "list commands", "show me what you can do", "help", "what can you do", "how does this work", "hello", "hi", "hey there", "commands",
         "show me examples", "i'm lost", "what should i type", "who are you", "help me", "how do i use this",
         "what do i say", "instructions", "what are you", "good morning", "hey", "what now", "examples",
         "how do i talk to you", "what commands do you know", "menu", "?", "i need help", "how does it work",
         "hello there", "can you help me", "what can i ask", "manual"],
"QUIT": ["bye now", "goodbye for now", "i want to quit", "let me out", "quit the program", "exit please", "close the program", "i'm leaving", "back to the a prompt", "go back to cp/m", "stop the program", "ok bye", "bye", "quit", "exit", "goodbye", "i'm done", "leave", "back to cp/m", "stop", "that's all",
         "see you", "end", "close", "good bye", "quit please", "exit now", "i'm finished", "log off",
         "turn off", "go back to the prompt", "done", "see you later", "shut down", "bye bye", "cya",
         "that will be all", "return to cp/m", "get out", "finish", "end session", "good night"],
"CLEAR": ["cls", "clear", "clear the screen", "clear screen", "clean the screen", "wipe the screen",
          "erase the screen", "empty the screen", "blank the screen", "reset the screen", "clr", "home",
          "new page", "clear the display", "wipe screen", "screen clear", "make the screen empty",
          "clean up the screen", "clear everything off the screen", "clear the terminal", "cls please",
          "clear it all", "fresh screen", "start with a clean screen", "get rid of all this text",
          "clear the console", "page", "clear all the text", "wipe the display", "clean screen"],
"UNKNOWN": ["what is the time now", "how are you today", "tell me something", "i like trains", "do you like music", "what's your name", "play a song for me on the radio", "what is the meaning of life", "where do you live", "tell me about cars", "i love pizza", "is it going to rain", "what year is it", "teach me math", "say something funny", "how big is the sun", "open the window", "turn up the volume", "draw a picture", "what is a computer", "what's the weather", "tell me a joke", "how old are you", "make me a sandwich", "what time is it",
            "calculate 2+2", "i like cars", "sing a song", "the quick brown fox", "my name is sam",
            "what is the capital of france", "do you love me", "format the disk", "how fast is a z80",
            "who won the game", "order a pizza", "turn on the lights", "what day is it", "tell me a story",
            "are you smart", "i am hungry", "what's two plus two", "write a poem", "how tall is everest",
            "buy a new disk", "call my mom", "send an email", "what is love", "the sky is blue",
            "can you dance", "why is the sky blue", "i'm bored", "make it rain", "translate this",
            "connect to the internet", "how much memory do you have", "nice", "ok", "cool", "yes", "no",
            "maybe", "banana", "purple monkey dishwasher", "set an alarm", "play some music on spotify",
            "what is your favorite color", "drive me home", "the cat sat on the mat", "who made you"],
}
# ---- small talk: greetings leave HELP, chat topics become classes
from chat_data import TOPICS, QUIT_REPLIES, UNKNOWN_REPLIES
_greet = {"hello", "hi", "hey there", "hey", "good morning", "hello there", "who are you", "what are you"}
T["HELP"] = [t for t in T["HELP"] if t not in _greet]
T["UNKNOWN"] = ["i like trains", "what is the meaning of life", "where do you live", "tell me about cars",
    "i love pizza", "how big is the sun", "open the window", "turn up the volume", "what is a computer",
    "make me a sandwich", "the quick brown fox", "my name is sam", "what is the capital of france",
    "format the disk", "who won the game", "order a pizza", "turn on the lights", "tell me a story",
    "write a poem", "how tall is everest", "buy a new disk", "call my mom", "what is love", "the sky is blue",
    "can you dance", "why is the sky blue", "make it rain", "translate this", "maybe", "banana",
    "purple monkey dishwasher", "set an alarm", "drive me home", "the cat sat on the mat", "how far is the moon",
    "do you like dogs", "what's for lunch", "where is paris", "how do planes fly", "my cat is orange",
    "the car is red", "who is the president", "what is a black hole", "teach me french", "i have homework",
    "lend me some money", "open the door", "fix my bike", "what should i wear", "is the earth round"]
for _n, _p, _r in TOPICS: T[_n] = _p
CLASSES = CLASSES + [t[0] for t in TOPICS]
WRAP_PRE = [""] * 10 + ["please ", "can you ", "could you ", "would you ", "i want to ", "i'd like to ",
            "i need to ", "let's ", "go ahead and ", "hey, ", "now ", "ok ", "computer, ", "just "]
WRAP_SUF = [""] * 10 + [" please", " now", " for me", " thanks", "?", "!", ".", " right now", " ok"]
NOWRAP = {"HELP", "QUIT", "UNKNOWN", "CLEAR"} | {t[0] for t in TOPICS}

def typo(s):
    if len(s) < 3 or R.random() > (0.5 if len(s) <= 6 else 0.2): return s
    i = R.randrange(len(s) - 1); k = R.random()
    if k < 0.33: return s[:i] + s[i+1:]
    if k < 0.66: return s[:i] + s[i+1] + s[i] + s[i+2:]
    return s[:i] + R.choice("abcdefghijklmnopqrstuvwxyz") + s[i+1:]

def gibberish():
    return " ".join("".join(R.choice("abcdefghijklmnopqrstuvwxyz") for _ in range(R.randint(2, 8)))
                    for _ in range(R.randint(1, 5)))

def make(cls):
    if cls == "UNKNOWN" and R.random() < 0.3: return gibberish()
    t = R.choice(T[cls])
    s = (t.replace("{f2}", F()).replace("{f}", F()).replace("{p}", P()).replace("{d2}", drive())
          .replace("{d}", drive()).replace("{g}", G()))
    if cls not in NOWRAP or R.random() < 0.3:
        s = R.choice(WRAP_PRE) + s + R.choice(WRAP_SUF)
    if R.random() < 0.5: s = s.upper()
    return typo(s)

# hand-written sentences never produced verbatim by the templates
HAND = [("what's on b", "LIST"), ("show me what is on the second drive", "LIST"), ("list the floppy", "LIST"),
        ("which files do i have here", "LIST"), ("give me the directory of drive a", "LIST"),
        ("where is my letter", "FIND"), ("can you find startrek.bas", "FIND"), ("is notes.txt somewhere", "FIND"),
        ("look for the basic files", "FIND"), ("where did my story go", "FIND"),
        ("show me readme", "SHOW"), ("type letter.txt", "SHOW"), ("let me read notes.txt", "SHOW"),
        ("what does poem.txt say", "SHOW"), ("display diary.txt on screen", "SHOW"),
        ("copy my text files to b", "COPY"), ("back up all my letters to drive b", "COPY"),
        ("make a copy of game.bas", "COPY"), ("copy notes.txt to notes.bak", "COPY"),
        ("please copy everything onto disk b", "COPY"),
        ("rename notes.txt to old.txt", "RENAME"), ("call letter.txt mom.txt", "RENAME"),
        ("change the name of game.bas to chess.bas", "RENAME"), ("ren new.txt=old.txt", "RENAME"),
        ("delete the temp files", "ERASE"), ("get rid of all the backups", "ERASE"), ("erase *.bak", "ERASE"),
        ("remove old.txt", "ERASE"), ("i don't need diary.bak", "ERASE"),
        ("move my letters to b", "MOVE"), ("transfer the games to drive b", "MOVE"),
        ("put story.txt on disk b", "MOVE"), ("move notes.txt over to b", "MOVE"),
        ("run startrek", "RUN"), ("play chess", "RUN"), ("start mbasic", "RUN"), ("launch the maze game", "RUN"),
        ("i want to play zork", "RUN"),
        ("help", "HELP"), ("hi there", "GREET"), ("what can i do here", "HELP"), ("how do i use you", "HELP"),
        ("bye", "QUIT"), ("i'm done now", "QUIT"), ("exit to cp/m", "QUIT"), ("goodbye computer", "QUIT"),
        ("what's the time", "TIME"), ("tell me something funny", "JOKE"), ("i like trains", "UNKNOWN"),
        ("how is the weather today", "WEATHER"),
        ("show it", "SHOW"), ("delete it", "ERASE"), ("erase all files on b", "ERASE"), ("copy it to b", "COPY"),
        ("run it", "RUN"), ("move them to b", "MOVE"), ("where is it", "FIND"), ("list a", "LIST"),
        ("what is on this disk", "LIST"), ("dir", "LIST"), ("show me all my files", "LIST"),
        ("which disk has the poem", "FIND"), ("search everywhere for guess", "FIND"),
        ("open the poem", "SHOW"), ("read me the story", "SHOW"), ("type it out", "SHOW"),
        ("copy the poem to drive b", "COPY"), ("make a spare of letter.txt", "COPY"), ("back up my stuff to b", "COPY"),
        ("rename the poem to song.txt", "RENAME"), ("call it diary.txt", "RENAME"),
        ("wipe drive b", "ERASE"), ("throw away the old letters", "ERASE"), ("trash it please", "ERASE"),
        ("move everything to b", "MOVE"), ("take the poem over to drive b", "MOVE"),
        ("play the guess game", "RUN"), ("start guess", "RUN"), ("fire up stat", "RUN"), ("run mbasic please", "RUN"),
        ("what are the commands", "HELP"), ("how does it work", "HELP"),
        ("quit now", "QUIT"), ("ok i'm finished", "QUIT"),
        ("i'm tired", "TIRED"),
        ("play some music", "MUSIC"), ("how far is the moon", "UNKNOWN"),
        ("cls", "CLEAR"), ("clear", "CLEAR"), ("clear the screen please", "CLEAR"), ("wipe the screen clean", "CLEAR"),
        ("dur", "LIST"), ("lsit b", "LIST"), ("hlep", "HELP"), ("byee", "QUIT"), ("clear out the backups", "ERASE"),
        ("hey aaa how are you", "HOWAREYOU"), ("hello computer", "GREET"), ("what's your name again", "NAME"),
        ("who built this program", "MAKER"), ("how old r u", "AGE"), ("i feel really sad today", "SAD"),
        ("thank you very much", "THANKS"), ("haha that was funny", "LOL"), ("tell me another joke", "JOKE"),
        ("flip a coin for me", "COIN"), ("roll a dice please", "DICE"), ("what is the z80", "Z80"),
        ("are you a real person", "HUMAN"), ("how much ram do you have", "MEMORY"), ("i'm so bored", "BORED"),
        ("you are so smart", "PRAISE"), ("you're so dumb", "INSULT"), ("what day is today", "TIME"),
        ("can you go on the internet", "INTERNET"), ("draw me a dog", "DRAW"), ("what's 5 plus 5", "CALC"),
        ("what operating system are you on", "CPM"), ("what is your favourite colour", "COLOR"),
        ("do you remember what i said", "REMEMBER"), ("tell me your secret", "SECRET"),
        ("good evening aaa", "GOODTIME"), ("i'm back again", "LONGTIME"), ("what are you doing now", "DOING"),
        ("i'm starving", "HUNGRY"), ("i love you aaa", "LOVE"), ("yeah ok", "YES"), ("nope", "NO"),
        ("wow that's cool", "WOW"), ("pick a random number", "NUMBER"), ("say something interesting", "SAYSOME"),
        ("what is a neural network", "AI"), ("how fast is your cpu", "SPEED"), ("i have a headache", "SICK")]

# ---------------------------------------------------------------- QAT model
def q1(w, s):   # nearest odd level in {-3,-1,1,3}, straight-through
    q = torch.clamp(2 * torch.floor(w / s / 2) + 1, -3, 3)
    return w + (q * s - w).detach(), q

def ste_round(x): return x + (torch.round(x) - x).detach()

class Net(nn.Module):
    def __init__(s):
        super().__init__()
        s.s1 = 0.05
        s.W1 = nn.Parameter(torch.randn(NB, NH) * 0.05)
        s.b1 = nn.Parameter(torch.zeros(NH))
        s.W2 = nn.Parameter(torch.randn(NH, len(CLASSES)) * 0.1)
        s.b2 = nn.Parameter(torch.zeros(len(CLASSES)))
    def forward(s, X):
        w1, _ = q1(s.W1, s.s1)
        acc = X @ (w1 / s.s1) + s.b1 / s.s1           # integer-valued accumulator
        h = torch.clamp(ste_round(acc), 0, HMAX)        # h_int
        s2 = s.W2.abs().max().detach() / 127
        w2 = s.W2 + (torch.round(s.W2 / s2) * s2 - s.W2).detach()
        return s.s1 * (h @ w2) + s.b2

def vec(sents):
    X = torch.zeros(len(sents), NB)
    for i, t in enumerate(sents):
        for b in feats(t): X[i, b] += 1
    return X

def main():
    data = [(make(c), k) for k, c in enumerate(CLASSES) for _ in range(4000 if k < 12 else 2000)]
    R.shuffle(data)
    FL = [feats(d[0]) for d in data]; Y = torch.tensor([d[1] for d in data])
    print(len(data), "sentences", flush=True)
    def batch(idx):
        xb = torch.zeros(len(idx), NB)
        for r, i in enumerate(idx.tolist()):
            for b in FL[i]: xb[r, b] += 1
        return xb
    ev = torch.arange(0, len(Y), 8)
    X = batch(ev)
    Xh = vec([h[0] for h in HAND]); Yh = torch.tensor([CLASSES.index(h[1]) for h in HAND])
    torch.manual_seed(0)
    net = Net(); opt = torch.optim.Adam(net.parameters(), 3e-3)
    for ep in range(20):
        perm = torch.randperm(len(Y))
        for i in range(0, len(Y), 256):
            j = perm[i:i+256]
            xb = batch(j)
            xb = xb * (torch.rand_like(xb) > 0.2)              # hide 20% of the pieces
            loss = nn.functional.cross_entropy(net(xb), Y[j])
            opt.zero_grad(); loss.backward(); opt.step()
        if ep % 5 == 4:
            with torch.no_grad():
                a = (net(X).argmax(1) == Y[ev]).float().mean().item()
                ah = (net(Xh).argmax(1) == Yh).float().mean().item()
            print(f"ep {ep+1}  loss {loss.item():.3f}  train {a:.3f}  hand {ah:.3f}", flush=True)
    export(net)

# ---------------------------------------------------------------- integer model + export
def export(net):
    with torch.no_grad():
        _, q = q1(net.W1, net.s1)
        Q = q.int().tolist()
        B1 = torch.round(net.b1 / net.s1).int().tolist()
        s2 = net.W2.abs().max().item() / 127
        W2 = torch.round(net.W2 / s2).int().tolist()
        B2 = torch.round(net.b2 / (net.s1 * s2)).int().tolist()
    scale = net.s1 * s2
    MARGIN = round(1.5 / scale)       # logit margin 1.5 -> "Did you mean ...?"

    def infer(s):
        acc = list(B1)
        for b in feats(s):
            for j in range(NH): acc[j] += Q[b][j]
        h = [min(max(a, 0), HMAX) for a in acc]
        return [B2[k] + sum(h[j] * W2[j][k] for j in range(NH)) for k in range(len(CLASSES))]

    ok = 0; amb = 0
    for s, c in HAND:
        o = infer(s); top = max(range(len(o)), key=lambda k: o[k])
        srt = sorted(o, reverse=True)
        mark = "" if CLASSES[top] == c else "   <-- want " + c
        if srt[0] - srt[1] < MARGIN: amb += 1; mark += "  (ask)"
        ok += CLASSES[top] == c
        print(f"  {s:42s} {CLASSES[top]:8s}{mark}")
    print(f"integer model, hand-written: {ok}/{len(HAND)}  ambiguous {amb}")
    rng = max(abs(v) for v in B1); assert rng < 30000
    assert all(abs(v) < 2**23 for v in B2)

    enc = {-3: 0, -1: 1, 1: 2, 3: 3}
    L = ["; generated by train.py - do not edit", f"NHID equ {NH}", f"NCLS equ {len(CLASSES)}",
         f"MARGIN equ {MARGIN}"]
    def dw(name, a): L.append(name + ":"); [L.append("  dw " + ",".join(str(v) for v in a[i:i+16])) for i in range(0, len(a), 16)]
    dw("TA", TA); dw("TB", TB); dw("TC", TC); dw("TD", TD)
    dw("B1", [v & 0xFFFF for v in B1])
    L.append("B2:")
    for v in B2: v &= 0xFFFFFF; L.append(f"  db {v & 255},{(v >> 8) & 255},{v >> 16}")
    L.append("W2:")
    for j in range(NH): L.append("  db " + ",".join(str(v & 255) for v in W2[j]))
    L.append("W1:")
    for b in range(NB):
        by = []
        for k in range(0, NH, 4):   # low bits first: weight k in bits 0-1
            by.append(sum(enc[Q[b][k + i]] << (2 * i) for i in range(4)))
        L.append("  db " + ",".join(str(v) for v in by))
    # class names, chat constants and answers
    L.append("CLSNAMES:")
    for c in CLASSES: L.append(f'  db "{c}",0')
    for k, c in enumerate(CLASSES):
        if k >= 12: L.append(f"C_{c} equ {k}")
    reps = {"QUIT": QUIT_REPLIES, "UNKNOWN": UNKNOWN_REPLIES}
    reps.update({n: r for n, p, r in TOPICS})
    L.append("REPTAB:")
    for c in CLASSES: L.append(f"  dw R_{c}" if c in reps else "  dw 0")
    def asmstr(t):
        out = []; cur = ""
        for ch in t:
            if ch == "\n": out += ([f'"{cur}"'] if cur else []) + ['13,10,"  "']; cur = ""
            elif ord(ch) < 8: out += ([f'"{cur}"'] if cur else []) + [str(ord(ch))]; cur = ""
            else: cur += ch
        if cur: out.append(f'"{cur}"')
        return ",".join(out + ["0"])
    for c in CLASSES:
        if c in reps:
            L.append(f"R_{c}: db {len(reps[c])}")
            for r in reps[c]: assert '"' not in r; L.append("  db " + asmstr(r))
    open("../src/model.inc", "w").write("\n".join(L) + "\n")
    import json
    json.dump({"Q": Q, "B1": B1, "W2": W2, "B2": B2, "MARGIN": MARGIN}, open("model.json", "w"))
    print("model.inc written,", NB * NH // 4, "bytes of 2-bit weights")

if __name__ == "__main__":
    main()
