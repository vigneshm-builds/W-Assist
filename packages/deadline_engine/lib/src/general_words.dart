/// The words that tell what a message about something general is about.
library;

RegExp words(String any) => RegExp(
  '(?<![\\p{L}\\p{N}])(?:$any)(?![\\p{L}\\p{N}])',
  unicode: true,
  caseSensitive: false,
);

/// The sort of thing a general message is about.
enum GeneralKind {
  payment,
  form,
  interview,
  event,
  appointment,
  travel,
  study,
  dayOff,
  news,
}

/// What [text] is about, or null when no word tells.
GeneralKind? generalKindOf(String text) {
  if (dayOff.hasMatch(text)) return GeneralKind.dayOff;
  for (final MapEntry(key: kind, value: names) in kindWords.entries) {
    if (names.hasMatch(text)) return kind;
  }
  return chatNews.hasMatch(text) ? GeneralKind.news : null;
}

/// What names each kind. The longest name that fits counts.
final kindWords = {
  GeneralKind.payment: words(
    r'fees?|bills?|invoices?|payments?|emi|(?:insurance|policy|your) premium|premium (?:due|payment)|rent|dues|instal?lments?|'
    r'challan|loan repayment|policy renewal|recharge|(?:rs|inr) ?\d+ (?:each|per head)',
  ),
  GeneralKind.form: words(
    r'bus pass(?: renewal)?|(?:exam |course |event )?registrations?|application (?:form|window|deadline)|applications?|'
    r'admissions?|enrol?lments?|nominations?|kyc|'
    r'document (?:verification|submission)|(?:\p{L}+ )?forms?|scholarships?|'
    r'internships?|(?:id|identity) cards?(?: photo)?|re-?valuation|'
    r'elective (?:selection|choice)|renewals?|bona ?fide(?: certificate)?|'
    r'(?:\p{L}+ )?certificates?|aadhaa?r(?: card)?(?: copy)?|mark ?sheets?|'
    r'(?:original |required )?documents?|photo ?cop(?:y|ies)|xerox|'
    r'passport size photos?|library (?:books?|dues)|declaration|undertaking',
  ),
  GeneralKind.interview: words(
    r'placement training|interviews?|online assessment|oa|assessment (?:test|link)|'
    r'online coding (?:test|exam)|coding (?:test|challenge|contest)|'
    r'(?:hiring|skill) (?:test|challenge)|recruitment|walk-?in|aptitude (?:test|round)|'
    r'(?:technical|hr|coding|final|first|second) round|placement drive|'
    r'campus drive|placements?|recruitment drive|pre-?placement talk|group discussion|'
    r'(?!(?:google|one|the|in|to|my|your|our|shared|this|that|blood|vaccination|'
    r'donation|cleanliness|a|flash|pen|hard|test|on) )\p{L}+ drive(?! link)',
  ),
  GeneralKind.event: words(
    r'workshops?|webinars?|hackathons?|conferences?|symposium|'
    r'guest lectures?|orientation|meetings?|bootcamps?|convocation|'
    r'graduation|contests?|competitions?|inauguration|farewell|freshers|'
    r'(?:blood donation |training )?camp|training programme?|'
    r'(?:annual|sports|cultural) day|fests?|expo|ceremony|'
    r'(?:blood donation|vaccination|donation|cleanliness) drive|'
    r'(?:parents?.?|alumni|sports|staff|class|club|dept|department) meet|'
    r'(?:photo|training|doubt|q ?& ?a|info|awareness) session|photo ?shoot|'
    r'rehearsals?|auditions?|elections?|inspection|calendar invite',
  ),
  GeneralKind.appointment: words(
    r'appointments?|consultation|check-?up|slot booking|counsell?ing',
  ),
  GeneralKind.travel: words(
    r'iv|flights?|trains?|bus|buses|trip|tour|journey|boarding|industrial visit|pnr|'
    r'bookings?|tickets?',
  ),
  GeneralKind.study: words(
    r'assignments?|quiz(?:zes)?|exams?|examinations?|tests?|viva|records?|'
    r'projects?|presentations?|submissions?|seminars?|lab|internals?|'
    r'practicals?|coursework|homework',
  ),
};

/// Kinds that the reader of class messages knows. In a chat they are its own.
final classWork = words(
  r'assignments?|quiz(?:zes)?|exams?|internals?|cias?|viva|records?|'
  r'observations?|practicals?|presentations?|retests?|seminars?|projects?|'
  r'reviews?|homeworks?|tests?|model|lab',
);

/// Asks for something or tells that something will take place.
final actionWords = words(
  r'pay|payable|paid by|register|submit|submitted by|attend|apply|complete|'
  r'upload|confirm|renew|due|overdue|last date|last day|deadline|scheduled|'
  r'required|mandatory|must|shortlisted|report (?:to|at|by)|collect|'
  r'closes?|closing|ends?|expires?|valid (?:till|until)|held|conducted|'
  r'reminder|leaves?|departs?|departure|starts?|begins?|before|kindly|'
  r'requested to|invited?|join|return(?:ed)?|bring|reach|assemble|gather|'
  r'verify|meet the|give your names?',
);

/// Asks for something that can be done too late.
final askWords = words(
  r'pay|register|submit|apply|upload|complete|confirm|renew|respond|reply|'
  r'rsvp|sign up|fill|return|verify|sign|accept',
);

/// Opens a question, also without its mark.
final asking = RegExp(
  r'^\W*(?:is|are|was|were|will|did|does|do|can|could|has|have|when|what|'
  r'where|who|why|how|which|any)\b',
  caseSensitive: false,
);

/// Says that what is known has changed, or will not be.
final movedWords = words(
  r'postponed|rescheduled|preponed|moved to|shifted to|changed to|extended|'
  r'new date|revised|advanced to|delayed',
);
final cancelWords = words(r'cancell?ed|called off|will not be held|scrapped');

/// Turns a cancellation into a warning.
final warningWords = words(
  r'otherwise|or else|failing which|unless|if|to avoid|in case|'
  r'failure to|non-?payment|liable to|without which',
);
final mayBeCancelled = words(
  r'(?:will|may|can|shall|would|could|might) (?:be|get|stand) '
  r'(?:\p{L}+ )?cancell?ed',
);

/// Matters by itself, with or without a date.
final strongWords = words(
  r'hall tickets?|admit cards?|offer letter|shortlisted|you have been selected|'
  r'(?:results?|marks|grades) (?:(?:is|are|has been|have been) )?'
  r'(?:now )?(?:out|announced|declared|published|released|available)|'
  r'payment (?:(?:was|has|is|could not be) )?(?:failed|processed|unsuccessful|declined|overdue)|overdue|'
  r'action required|action needed|final reminder|last date|deadline|'
  r'attendance (?:below|shortage|is low|warning)|'
  r'(?:subscription|membership|domain|plan|licen[cs]e) (?:renews|expires|ends)|'
  r'your interview|application status|your application|'
  r'(?:account|service|connection|subscription) (?:will be|has been|is) '
  r'(?:suspended|closed|blocked|deactivated|disconnected|locked)|'
  r'(?:class|classes|exam|exams|interview|meeting|event|flight|train|bus) '
  r'(?:(?:is|are|has been|have been|stands?) )?'
  r'(?:cancell?ed|postponed|rescheduled|suspended)|'
  r'appointment (?:confirmed|letter)|time ?table|exam schedule|fee receipt|'
  r'suspicious activity|unauthori[sz]ed|legal notice|summons|'
  r'(?:declared|is) a holiday|holiday (?:on|tomorrow|today|declared)|'
  r'(?:remain|remains|is|are) closed|'
  r'(?:room|venue|hall|timings?) (?:(?:is|has been|have been|are) )?'
  r'(?:changed|shifted|moved)',
);

/// Sells something.
final advertWords = RegExp(
  r'\d ?% ?(?:off|discount|cash ?back)|'
  r'(?<![\p{L}\p{N}])(?:flat \d+|sale|coupons?|promo ?codes?|use code|shop now|'
  r'buy now|order now|book now|limited[- ]time|limited period|offer ends|'
  r'offers? (?:for you|inside|valid|of the)|(?:exclusive|special|festive|best|'
  r'great|amazing|mega) (?:offers?|deals?|prices?|discounts?)|deals?|'
  r'discounts?|cash ?back|free trial|newsletter|weekly digest|daily digest|'
  r'new arrivals|just dropped|win (?:a|an|up to|big|exciting)|lowest prices?|'
  r'upgrade (?:to|now)|go premium|save (?:rs|inr|up to|big|\d|₹|\$)|'
  r'black friday|cyber monday|hurry|last chance|don.?t miss|'
  r'recommended for you|jobs? (?:you may|for you|alerts?|recommendations?)|'
  r'starting (?:at|from) (?:rs|inr|just|only|₹|\$)|free (?:shipping|delivery)|'
  r'early bird|enrol?l now|explore (?:our|now|courses|the)|trending|wishlist|'
  r'left in your cart|your cart|sponsored|unlock|refer (?:a friend|and earn)|'
  r'pre-?approved|personal loan|credit card offer|gift ?cards?|giveaway|'
  r'(?:liked|commented on|reacted to|shared) (?:your|a) (?:post|photo|video)|'
  r'started following you|people you may know|connection request|'
  r'suggested for you|(?:who |people )?viewed your profile|'
  r'new (?:jobs|internships)|courses? (?:from|at) (?:rs|inr|₹|\$)|who viewed your profile|new followers?)(?![\p{L}\p{N}])',
  unicode: true,
  caseSensitive: false,
);

/// In a chat, what needs no date to be worth listing.
final chatNews = words(
  r'(?:class|lecture|lab|session|exam|test|meeting)\p{L}* .{0,30}'
  r'(?:in|at|to) (?:room|hall|block|lab|seminar hall|auditorium) ?\S*|'
  r'(?:room|venue|hall|class ?room) (?:is |has been |got )?'
  r'(?:changed|shifted|moved)(?: to)?|'
  r'(?:results?|marks|grades) (?:is |are |has been |have been )?(?:now )?'
  r'(?:out|announced|declared|published|released)|'
  r'(?:hall tickets?|admit cards?) (?:is |are |can be |will be |have been )?'
  r'(?:now )?(?:out|issued|available|released|collected|downloaded|given)|'
  r'time ?table (?:is |has been )?(?:out|released|changed|published|updated)|'
  r'(?:marks|grades|attendance)\s+(?:is |are |have been |has been )?'
  r'(?:uploaded|updated|entered)|'
  r'attendance (?:shortage|list|report)(?: list)? (?:is |has been )?'
  r'(?:out|released|published|shared)|'
  r'(?:class|lecture|lab|exam|test|meeting)\p{L}* '
  r'(?:is |has been |got )?(?:shifted|moved|changed) to (?=[\p{L} -]*\d)[\p{L} -]*\d+|'
  r'(?:hour|period|class|lab)\p{L}* (?:is |has been |got )?(?:free|cancell?ed)',
);

/// In a chat, what is worth knowing when it names a day.
final datedNews = words(
  r'working day|day order|(?:follow|followed) .{0,20}time ?table|'
  r'dress ?code|formals|formal dress|uniform|'
  r'(?:semester|sem|college|classes|class|vacation|holidays|exams?|school) '
  r'(?:will )?(?:starts?|begins?|re-?opens?|commences?|resumes?|ends?)|'
  r'(?:wi-?fi|internet|server|portal|website|lift|mess|canteen|gate|'
  r'(?:water|power)(?: supply)?|electricity) (?:will be |is |will )?'
  r'(?:down|closed|shut|stopped|cut|off|not available|unavailable|'
  r'under maintenance)|'
  r'(?:class|lecture|lab|session)\p{L}* .{0,40}\d ?(?:am|pm)|'
  r'meet (?:the )?(?:hod|principal|dean|mentor|warden|class advisor)|'
  r'(?:hall tickets?|results?|marks) .{0,30}(?:on|by|from)',
);

/// A day off.
final dayOff = words(
  r'(?:is |are |declared |has been declared )?(?:a )?holiday|'
  r'(?:college|school|office|university|campus|library|bank|hostel|mess) '
  r'(?:is|are|will be|will remain|remains?) (?:closed|shut)|'
  r'no (?:class|classes|college|school)|'
  r'^(?:naalaiku|tomorrow|today|inniku|innaikku) (?:college |school )?leave|'
  r'(?:college|school) (?:leave|illa|illai|ila|kidayathu)|'
  r'(?:class|classes) (?:is |are |has been |have been )?(?:cancell?ed|suspended)|'
  r'(?:power|water) (?:cut|shutdown|supply (?:cut|will be off))',
);

/// What a chat says about its writer, about a wish or a guess.
final notNews = words(
  r'my|mine|i|i.?m|i.?ve|we should|let.?s|lets|if|unless|whether|hope|wish|'
  r'maybe|may be|might|think|guess|heard|probably|perhaps|planning|suppose|'
  r'imagine|would be|was|were|had|yesterday|last (?:week|month|year)|'
  r'went|got over|is over|(?:she|he) (?:has|is|got)|rumou?rs?|fake|lol|haha|not sure|anyone|anybody|shall|can we|could we',
);

/// Says that what a chat tells is not certain.
final guessWords = words(
  r'maybe|may be|might|think|guess|heard|probably|perhaps|rumou?rs?|not sure|'
  r'fake|hope|suppose',
);

/// Tells of what is over.
final overWords = words(
  r'was|were|had|went|got over|is over|over|yesterday|started|ended|came|'
  r'reached|finished|completed|done|mudinj\p{L}*',
);

/// Words that cannot be part of a name such as "TCS interview".
final notName = words(
  r'a|an|the|this|that|these|those|your|our|my|his|her|their|its|all|any|no|'
  r'for|of|on|in|at|to|by|from|with|and|or|but|so|as|is|are|was|be|been|'
  r'will|have|has|had|do|does|please|pls|kindly|dear|hi|hello|hey|students?|'
  r'everyone|guys|friends|sir|madam|mam|team|pay|submit|attend|register|'
  r'complete|fill|upload|bring|remember|reminder|gentle|note|important|'
  r'urgent|update|notice|attention|there|tomorrow|today|tonight|next|coming|'
  r'last|date|final|also|only|one|new|day|due|about|regarding|before|after|'
  r'monday|tuesday|wednesday|thursday|friday|saturday|sunday|january|'
  r'february|march|april|may|june|july|august|september|october|november|'
  r'december|jan|feb|mar|apr|jun|jul|aug|sept?|oct|nov|dec|am|pm|we|you|'
  r'n(?:a|aa)la\p{L}*|inn\p{L}*k\p{L}*|indha|antha|oda|link|submit(?:ted)?|'
  r'they|it|not|get|got|collect|book|confirm|renew|join|start|scheduled',
);
