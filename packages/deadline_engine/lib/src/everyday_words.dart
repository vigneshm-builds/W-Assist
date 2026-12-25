/// Words that stand before "assignment" or "quiz" without being a subject.
///
/// They are not in the lexicon, for the readers take every word there as one
/// with a meaning of its own.
library;

/// They describe the work, and the subject can stand before them: "physics
/// online quiz".
const describingWords = {
  'lab', 'laboratory', 'unit', 'online', 'offline', 'surprise', 'final', //
  'weekly', 'monthly', 'daily', 'theory', 'written', 'oral', 'mini', 'main',
  'first', 'second', 'third', 'fourth', 'fifth', 'last', 'semester', 'sem',
  'mid', 'end', 'term', 'group', 'team', 'individual', 'class', 'pending',
  'remaining', 'digital', 'handwritten', 'hand', 'mock', 'practice', 'sample',
  'open', 'book', 'short', 'long', 'small', 'big', 'new', 'old', 'next',
  'upcoming', 'coming', 'current', 'graded', 'optional', 'compulsory',
  'mandatory', 'internal', 'external', 'objective', 'mcq', 'mcqs', 'module',
  'chapter', 'series', 'revision', 'extra', 'bonus', 'complete', 'completed',
  'full', 'entire', 'whole', 'half', 'announced', 'scheduled', 'planned',
  'postponed', 'cancelled', 'moodle', 'quick', 'easy', 'tough', 'hard',
  'simple', 'important', 'previous', 'earlier', 'later', 'same', 'other',
  'another', 'different', 'actual', 'real', 'proper', 'regular', 'special',
  'makeup', 'improvement', 'supplementary', 'arrear', 'backlog', 'university',
  'college', 'department', 'dept', 'course', 'subject', 'elective',
};

/// Subjects that the lexicon has for another reason: "8 math" is a score.
const surelySubjects = {'math', 'maths'};

/// They end the search: what stands before them is not about this work.
const everydayWords = {
  // Who and whose.
  'i', 'we', 'you', 'he', 'she', 'it', 'they', 'me', 'us', 'him', 'them', //
  'my', 'your', 'ur', 'our', 'his', 'her', 'their', 'its', 'mine', 'yours',
  'who', 'whose', 'whom', 'which', 'what', 'when', 'where', 'why', 'how',
  'that', 'this', 'these', 'those', 'there', 'here', 'someone', 'somebody',
  'anyone', 'anybody', 'everyone', 'everybody', 'nobody', 'none', 'one',
  'ones', 'all', 'both', 'each', 'every', 'any', 'some', 'many', 'much', 'few',
  'most', 'several', 'guys', 'guy', 'friends', 'friend', 'frnds', 'dear',
  'students', 'student', 'folks', 'people', 'team', 'bro', 'bros', 'dude',
  'da', 'dei', 'di', 'machi', 'macha', 'machan', 'nanba', 'nanbargale',
  'makkale', 'thala', 'boys', 'girls', 'sir', 'sirs', 'mam', 'maam', 'madam',
  'miss', 'staff', 'faculty', 'prof', 'professor', 'teacher', 'hod', 'rep',
  'cr', 'am', 'anna', 'akka',
  // Small words.
  'a', 'an', 'the', 'and', 'or', 'but', 'nor', 'so', 'if', 'then', 'than',
  'as', 'at', 'by', 'for', 'from', 'in', 'into', 'of', 'off', 'on', 'onto',
  'out', 'over', 'to', 'up', 'upon', 'with', 'without', 'within', 'about',
  'after', 'before', 'since', 'till', 'until', 'during', 'between', 'under',
  'via', 'per', 'regarding', 'reg', 'also', 'too', 'just', 'only', 'even',
  'still', 'yet', 'again', 'already', 'now', 'soon', 'today', 'tomorrow',
  'yesterday', 'tonight', 'morning', 'afternoon', 'evening', 'night', 'always',
  'never', 'ever', 'once', 'twice', 'maybe', 'perhaps', 'no', 'not', 'yes',
  'ok', 'okay', 'hi', 'hello', 'hey', 'good', 'great', 'nice', 'thanks',
  'thank', 'sorry', 'please', 'pls', 'plz', 'kindly', 'note', 'reminder',
  'remainder', 'attention', 'announcement', 'notice', 'update', 'updates',
  'news', 'info', 'important', 'imp', 'urgent', 'fyi', 'hence', 'because',
  'therefore', 'however', 'anyway', 'btw', 'actually', 'finally', 'lastly',
  'firstly', 'secondly', 'really', 'very', 'more', 'less', 'least', 'else',
  'like', 'such', 'well', 'back', 'instead', 'either', 'neither',
  // Doing something with it.
  'be', 'is', 'are', 'was', 'were', 'been', 'being', 'has', 'have', 'had',
  'having', 'do', 'does', 'did', 'done', 'doing', 'will', 'would', 'shall',
  'should', 'can', 'could', 'may', 'might', 'must', 'need', 'needs', 'needed',
  'want', 'wants', 'let', 'lets', 'get', 'gets', 'got', 'getting', 'give',
  'gives', 'gave', 'given', 'giving', 'take', 'takes', 'took', 'taken',
  'taking', 'make', 'makes', 'made', 'making', 'go', 'goes', 'going', 'went',
  'come', 'comes', 'came', 'see', 'saw', 'seen', 'look', 'check', 'checked',
  'checking', 'know', 'knows', 'think', 'say', 'says', 'said', 'saying',
  'tell', 'tells', 'told', 'telling', 'ask', 'asks', 'asked', 'asking',
  'submit', 'submits', 'submitted', 'submitting', 'upload', 'uploads',
  'uploaded', 'uploading', 'send', 'sends', 'sent', 'sending', 'share',
  'shared', 'sharing', 'post', 'posted', 'posting', 'mail', 'mailed', 'email',
  'write', 'writes', 'wrote', 'writing', 'read', 'reading', 'finish',
  'finished', 'finishing', 'completing', 'start', 'started', 'starting',
  'begin', 'began', 'prepare', 'prepared', 'preparing', 'study', 'studied',
  'studying', 'learn', 'attend', 'attended', 'attending', 'bring', 'brings',
  'brought', 'bringing', 'collect', 'collected', 'collecting', 'print',
  'printed', 'copy', 'copied', 'show', 'showed', 'shown', 'showing', 'sign',
  'signed', 'keep', 'kept', 'keeping', 'put', 'putting', 'conduct',
  'conducted', 'conducting', 'conducts', 'hold', 'held', 'holding', 'announce',
  'announces', 'schedule', 'plan', 'planning', 'expect', 'expecting',
  'expected', 'remember', 'forget', 'forgot', 'forgotten', 'missed',
  'missing', 'skip', 'skipped', 'postpone', 'cancel', 'move', 'moved',
  'moving', 'shift', 'shifted', 'change', 'changed', 'extend', 'extended',
  'assign', 'assigned', 'create', 'created', 'add', 'added', 'open', 'opened',
  'opens', 'opening', 'close', 'closed', 'closes', 'closing', 'turn',
  'clear', 'cleared', 'clearing', 'help', 'use', 'used', 'using', 'work',
  'working', 'solve', 'solved', 'solving', 'type', 'typed', 'typing', 'scan',
  'scanned', 'scanning', 'attach', 'attached', 'fill', 'filled', 'filling',
  'pay', 'paid', 'register', 'registered', 'join', 'joined', 'left', 'leave',
  'pannunga', 'pannu', 'panna', 'podunga', 'kudunga', 'mudinga', 'ezhuthunga',
  'ready', 'due', 'late', 'free', 'busy', 'sure', 'right', 'wrong', 'correct',
  'incorrect', 'fake', 'true', 'false',
  // Things around it.
  'verification', 'evaluation', 'correction', 'submission', 'attendance',
  'reference', 'practise', 'purpose', 'tests', 'viva',
  'date', 'dates', 'day', 'days', 'week', 'weeks', 'month', 'months', 'year',
  'years', 'hour', 'hours', 'time', 'timing', 'timings', 'marks', 'mark',
  'score', 'result', 'results', 'syllabus', 'portion', 'portions', 'topic',
  'topics', 'question', 'questions', 'answer', 'answers', 'paper', 'papers',
  'sheet', 'page', 'pages', 'pdf', 'ppt', 'doc', 'docs', 'link', 'links',
  'file', 'files', 'form', 'forms', 'photo', 'video', 'message', 'msg',
  'group', 'section', 'batch', 'hall', 'room', 'venue', 'whatsapp', 'google',
  'classroom', 'gcr', 'teams', 'meet', 'zoom', 'portal', 'website', 'site',
  'drive', 'exam', 'holiday', 'period', 'session', 'sessions',
  // Tanglish.
  'enna', 'ena', 'inga', 'anga', 'inniku', 'innaiku', 'naalaiku', 'naalai',
  'antha', 'andha', 'intha', 'indha', 'entha', 'endha', 'oru', 'rendu',
  'moonu', 'ellarum', 'ellam', 'ellaarum', 'ungaloda', 'namma', 'unga',
  'enga', 'avanga', 'ivanga', 'avan', 'aval', 'naan', 'nan', 'nee', 'neenga',
  'yaaru', 'yaar', 'epdi', 'eppo', 'epo', 'yen', 'sari', 'seri', 'apo',
  'appo', 'ipo', 'ippo', 'innum', 'mattum', 'vera', 'adutha', 'athu', 'adhu',
  'ithu', 'idhu', 'la', 'le', 'ku', 'oda', 'kooda', 'thaan', 'dhaan',
};
