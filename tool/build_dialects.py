import json, csv, sys, os
root = sys.argv[1]
en = json.load(open(f'{root}/assets/i18n/en.json', encoding='utf-8'))
hi = json.load(open(f'{root}/assets/i18n/hi.json', encoding='utf-8'))
assert set(en) == set(hi), set(en) ^ set(hi)

gbm = {
"app.tagline":"तुमारु दिल। तुमारी जाँच। तुमारी भाषा मा।",
"common.ok":"ठीक च","common.yes":"हाँ","common.no":"ना","common.back":"पैथर","common.next":"अगनै",
"common.save":"सेव कारा","common.submit":"भेजा","common.cancel":"रैण द्या","common.close":"बंद कारा",
"common.done":"ह्वे ग्ये","common.loading":"जरा रुका...","common.retry":"फिर कोसिस कारा","common.view":"द्याखा",
"common.add":"जोड़ा","common.confirm":"पक्कु कारा","common.today":"आज",
"lang.choose.title":"अपणि भाषा चुना",
"lang.choose.subtitle":"सब्बि बात इ भाषा मा दिखेलि। तुम येतैं बाद मा प्रोफ़ाइल मा बदल सकदां।",
"lang.draftWarning":"ये भाषा की जाँच अभि गढ़वळि बोलण वळा कना छन। जरूरी स्वास्थ्य बात हिन्दी मा भी दिखये जांदन।",
"nav.home":"घौर","nav.inr":"मेरु INR","nav.reports":"मेरि रिपोर्ट","nav.medicines":"मेरि दवै","nav.profile":"प्रोफ़ाइल",
"home.greeting":"नमस्कार, {name} जी","home.mySurgery":"मेरु ऑपरेशन","home.inrTarget":"मेरि INR सीमा",
"home.lastInr":"पिछलु INR","home.nextInr":"अगलि INR जाँच","home.status":"अबारि की हालत",
"home.instructions":"मेरा डाक्टर की बात","home.getHelp":"मदद ल्या",
"home.emergencyBody":"छाति मा भारी पीड़, भौत साँस फुलण, बेहोसी, मुख/हाथ/खुट्टा मा कमजोरी, बुलण मा दिक्कत या भौत खून बगण: अबारि 108 पर फोन कारा या नजदीक का अस्पताल जावा।",
"home.call108":"108 पर फोन कारा (एम्बुलेंस)","home.call112":"112 पर फोन कारा (इमरजेंसी)",
"home.callContact":"{name} तैं फोन कारा","home.dayAfterDischarge":"छुट्टी का बाद {n}वां दिन",
"home.checkSymptoms":"मि कन महसूस कनु छौं?","home.askTeam":"अपणि इलाज टीम तैं संदेस भेजा",
"home.nextVisit":"मेरि अगलि मुलाकात","home.noVisit":"क्वी मुलाकात तय नी च","home.timeline":"मेरि 90 दिन की रिकवरी",
"home.inrPlanPending":"तुमारा क्लिनिक न अभि तुमारि INR सीमा तय नि कार। ऊ तुमसे बात करला।",
"home.noInrNeeded":"तुमारा डाक्टर न खून पतलु करण वळि इनि दवै नि लेखि जैका बान INR जाँच जरूरी हो।",
"status.ok":"सीमा का भितर","status.contactToday":"आजी क्लिनिक से बात कारा","status.urgent":"तुरंत",
"status.info":"क्लिनिक की राय को इंतजार","status.noResult":"अभि क्वी INR रिपोर्ट नी च",
"inr.title":"मेरु INR","inr.latest":"सबसे नयु INR","inr.add":"नई INR रिपोर्ट जोड़ा","inr.submit":"मेरि रिपोर्ट द्याखा",
"inr.sampleDate":"खून जाँच की तारीख","inr.confirmTitle":"जरा संख्या दुबारा द्याखा",
"inr.confirmBody":"तुमन INR {v} लेखि। क्या तुमारि रिपोर्ट मा ठीक यी लेख्यूं च?",
"inr.class.belowRange":"तुमारि सीमा से कम","inr.class.withinRange":"तुमारि सीमा का भितर",
"inr.class.aboveRange":"तुमारि सीमा से जादा","inr.class.criticalLow":"भौत कम - तुरंत ध्यान द्या",
"inr.class.criticalHigh":"भौत जादा - तुरंत ध्यान द्या","inr.class.noApprovedPlan":"क्लिनिक न सीमा तय नि कार",
"inr.review.pending":"क्लिनिक की जाँच बाकी च","inr.review.verified":"क्लिनिक न जाँच याल",
"inr.msg.within":"तुमारु INR तुमारि तय सीमा का भितर च।",
"inr.msg.continueAsPrescribed":"अपणि दवै ठीक उन्नि खांदा रावा जन डाक्टर न लेखि च, अर क्लिनिक की दिईं तारीख पर अगलि INR जाँच करावा।",
"inr.msg.below":"तुमारु INR तुमारि तय सीमा से कम च। येको मतलब ह्वे सकद कि तुमारु खून थक्का से बचाणा का बान पूरु पतलु नी च।",
"inr.msg.contactToday":"आजी अपणा INR क्लिनिक या इलाज करण वळा डाक्टर से राय ल्या।",
"inr.msg.noDoubleDose":"दवै की दुगणि खुराक नि खावा अर अफ्वी दवै मा बदलाव नि कारा।",
"inr.msg.above":"तुमारु INR तुमारि तय सीमा से जादा च। येसे खून बगण को खतरा बढ़ि सकद।",
"inr.msg.noDoseChange":"खून पतलु करण वळि दवै अफ्वी बंद नि कारा, नि छ्वड़ा अर खुराक नि बदला।",
"inr.msg.emergencySigns":"जु भौत खून बगणु हो, काळु मल आवु, पिसाब मा खून आवु, भारी मुंडपीड़ हो, बेहोसी हो या क्वी और गंभीर लक्षण हो, त तुरंत नजदीक का अस्पताल जावा या 108 पर फोन कारा।",
"inr.msg.criticalHigh":"तुमारा क्लिनिक की तय सीमा का हिसाब से तुमारु INR भौत जादा च। खून बगण को खतरा जादा ह्वे सकद।",
"inr.msg.criticalLow":"तुमारा क्लिनिक की तय सीमा का हिसाब से तुमारु INR भौत कम च। थक्का या लकवा को खतरा जादा ह्वे सकद।",
"inr.msg.contactNow":"अबारि अपणा क्लिनिक या डाक्टर से बात कारा। जु अगला कुछ घंटा मा बात नि ह्वे सकु, त आजी नजदीक का अस्पताल जावा।",
"inr.msg.askAboutTodaysDose":"आज की खुराक का बारा मा डाक्टर से पूछा। अफ्वी नि बदला।",
"inr.msg.strokeSigns":"जु मुख टेढ़ु ह्वे जावु, हाथ या खुट्टा कमजोर ह्वे जावु, या बोली साफ नि रावु, त तुरंत 108 पर फोन कारा।",
"inr.msg.noPlan":"तुमारि रिपोर्ट सेव ह्वे ग्ये। तुमारा क्लिनिक न अभि INR सीमा तय नि कार, इलै ऐप नि बतै सकदु कि यु जादा च या कम। क्लिनिक येतैं द्याखलु।",
"inr.msg.pendingVerification":"तुमारु क्लिनिक ये रिपोर्ट की जाँच करलु।",
"sym.title":"मि कन महसूस कनु छौं?","sym.intro":"हर सवाल को जवाब हाँ या ना मा द्या। यु बीमारी की पछ्याण नी च।",
"sym.q.chestPain":"क्या छाति मा पीड़ होणि च?","sym.q.breathless":"क्या साँस फुलणि च?",
"sym.q.palpitations":"क्या जिकुड़ि भौत तेज या बेढंग धड़कणि च?","sym.q.dizziness":"क्या रिंगुड़ी (चक्कर) ऐनी?",
"sym.q.fainted":"क्या तुम बेहोस ह्वेन?","sym.q.legSwelling":"क्या खुट्टों मा सूजन च?","sym.q.fever":"क्या जर (बुखार) च?",
"sym.q.woundProblem":"क्या ऑपरेशन का घौ मा लाली, पीड़ या पाणी/मवाद आणु च?",
"sym.q.bleeding":"क्या कखि बिटि अजीब खून आई (मसूड़ा, नाक, कटीं जगा, नीला निसाण)?",
"sym.q.blackStoolOrBloodUrine":"क्या काळु मल आई या पिसाब मा खून आई?",
"sym.q.neuro":"भारी मुंडपीड़, मुख/हाथ/खुट्टा मा कमजोरी, या बुलण मा दिक्कत?",
"sym.level.emergency":"इमरजेंसी: अबारि तुरंत मदद ल्या।","sym.level.sameDay":"आजी अपणि इलाज टीम से बात कारा।",
"sym.level.soon":"1-2 दिन का भितर अपणि इलाज टीम तैं बतावा।",
"sym.level.none":"तुमन क्वी खतरा वळु लक्षण नि बतै। अपणि रोज की देखभाल अर दवै जारी रखा।",
"sym.callAmbulance":"अबारि 108 पर फोन कारा या नजदीक का अस्पताल जावा।",
"sym.doNotWaitForApp":"ये ऐप से जवाब को इंतजार नि कारा।",
"sym.ifCannotReach":"जु आज तुमारि टीम से बात नि ह्वे सकु, त नजदीक का अस्पताल जावा।",
"help.title":"मदद ल्या","help.dontWait":"इमरजेंसी मा ऐप मा जवाब को इंतजार नि कारा।",
"meds.title":"मेरि दवै","meds.anticoag.title":"मेरि खून पतलु करण वळि दवै",
"meds.doNotChange":"या खुराक सिर्फ तुमारा डाक्टर बदल सकदन। अफ्वी नि बदला।",
"meds.todayQuestion":"क्या आज तुमन या दवै खै?","meds.taken":"खै याल","meds.missed":"छूटि ग्ये",
"meds.missedHelp":"जु खुराक छूटि जावु, त दुगणि खुराक नि खावा। अपणा क्लिनिक से पूछा क्य कन।",
"reports.title":"मेरि रिपोर्ट",
"notif.medicine":"{name} खाण को टैम","notif.inr":"INR जाँच को टैम ह्वे ग्ये। खून की जाँच करावा।",
}

kfy = {
"app.tagline":"तुमर दिल। तुमरि जाँच। तुमरि भाषा में।",
"common.ok":"ठीक छ","common.yes":"हाँ","common.no":"ना","common.back":"पछिल","common.next":"अघिल",
"common.save":"सेव करौ","common.submit":"भेजौ","common.cancel":"रैण दियौ","common.close":"बंद करौ",
"common.done":"है गो","common.loading":"थ्वड़ रुकौ...","common.retry":"फिर कोसिस करौ","common.view":"देखौ",
"common.add":"जोड़ौ","common.confirm":"पक्क करौ","common.today":"आज",
"lang.choose.title":"आपणि भाषा चुनौ",
"lang.choose.subtitle":"सबै बात यै भाषा में देखाली। तुम यकें बाद में प्रोफ़ाइल में बदलि सकछा।",
"lang.draftWarning":"यै भाषा कि जाँच अल्लै कुमाऊँनी बलाणी लोग करनई। जरूरी स्वास्थ्य बात हिन्दी में लै देखाई जानी।",
"nav.home":"घर","nav.inr":"म्यर INR","nav.reports":"म्येरि रिपोर्ट","nav.medicines":"म्येरि दवाइ","nav.profile":"प्रोफ़ाइल",
"home.greeting":"पैलाग, {name} ज्यू","home.mySurgery":"म्यर ऑपरेशन","home.inrTarget":"म्येरि INR सीमा",
"home.lastInr":"पछिल INR","home.nextInr":"अघिल INR जाँच","home.status":"अल्लै कि हालत",
"home.instructions":"म्यार डाक्टर कि बात","home.getHelp":"मदद लियौ",
"home.emergencyBody":"छाति में भारी पीड़, भौत सांस फुलण, बेहोसी, मुख/हात/खुट में कमजोरी, बलाण में दिक्कत या भौत खून बगण: अल्लै 108 में फोन करौ या नजीक क अस्पताल जाऔ।",
"home.call108":"108 में फोन करौ (एम्बुलेंस)","home.call112":"112 में फोन करौ (इमरजेंसी)",
"home.callContact":"{name} कैं फोन करौ","home.dayAfterDischarge":"छुट्टी बाद {n}ऊँ दिन",
"home.checkSymptoms":"मैं कसिक महसूस करनऊँ?","home.askTeam":"आपणि इलाज टीम कैं संदेस भेजौ",
"home.nextVisit":"म्येरि अघिल मुलाकात","home.noVisit":"क्वे मुलाकात तय न्हाँ","home.timeline":"म्येरि 90 दिनै रिकवरी",
"home.inrPlanPending":"तुमार क्लिनिक ल अल्लै तुमरि INR सीमा तय न्हैं करि। ऊँ तुमन दगै बात करल।",
"home.noInrNeeded":"तुमार डाक्टर ल खून पतल करणी इसि दवाइ न्हैं लेखि जैक लिजी INR जाँच जरूरी हो।",
"status.ok":"सीमा भितेर","status.contactToday":"आज्जै क्लिनिक दगै बात करौ","status.urgent":"तुरंत",
"status.info":"क्लिनिक कि राय क इंतजार","status.noResult":"अल्लै क्वे INR रिपोर्ट न्हाँ",
"inr.title":"म्यर INR","inr.latest":"सबन है नई INR","inr.add":"नई INR रिपोर्ट जोड़ौ","inr.submit":"म्येरि रिपोर्ट देखौ",
"inr.sampleDate":"खून जाँच कि तारीख","inr.confirmTitle":"थ्वड़ संख्या दुबारा देखौ",
"inr.confirmBody":"तुमुल INR {v} लेखौ। के तुमरि रिपोर्ट में ठीक योई लेखी छ?",
"inr.class.belowRange":"तुमरि सीमा है कम","inr.class.withinRange":"तुमरि सीमा भितेर",
"inr.class.aboveRange":"तुमरि सीमा है ज्यादा","inr.class.criticalLow":"भौत कम - तुरंत ध्यान दियौ",
"inr.class.criticalHigh":"भौत ज्यादा - तुरंत ध्यान दियौ","inr.class.noApprovedPlan":"क्लिनिक ल सीमा तय न्हैं करि",
"inr.review.pending":"क्लिनिक कि जाँच बाकि छ","inr.review.verified":"क्लिनिक ल जाँचि हालौ",
"inr.msg.within":"तुमर INR तुमरि तय सीमा भितेर छ।",
"inr.msg.continueAsPrescribed":"आपणि दवाइ ठीक उसै खानै रौ जसि डाक्टर ल लेखि छ, और क्लिनिक कि दी तारीख में अघिल INR जाँच करौ।",
"inr.msg.below":"तुमर INR तुमरि तय सीमा है कम छ। येक मतलब है सकूँ कि तुमर खून थक्क है बचूण लिजी पुर पतल न्हाँ।",
"inr.msg.contactToday":"आज्जै आपण INR क्लिनिक या इलाज करणी डाक्टर है राय लियौ।",
"inr.msg.noDoubleDose":"दवाइ कि दुगुण खुराक झन खाऔ और आफी दवाइ में बदलाव झन करौ।",
"inr.msg.above":"तुमर INR तुमरि तय सीमा है ज्यादा छ। यैल खून बगण क खतर बढ़ि सकूँ।",
"inr.msg.noDoseChange":"खून पतल करणी दवाइ आफी बंद झन करौ, झन छोड़ौ और खुराक झन बदलौ।",
"inr.msg.emergencySigns":"अगर भौत खून बगणौ, काव मल ऊणौ, पिसाब में खून ऊणौ, भारी ख्वरपीड़ हुणै, बेहोसी हुणै या क्वे और गंभीर लक्षण छ, तो तुरंत नजीक क अस्पताल जाऔ या 108 में फोन करौ।",
"inr.msg.criticalHigh":"तुमार क्लिनिक कि तय सीमा क हिसाबल तुमर INR भौत ज्यादा छ। खून बगण क खतर ज्यादा है सकूँ।",
"inr.msg.criticalLow":"तुमार क्लिनिक कि तय सीमा क हिसाबल तुमर INR भौत कम छ। थक्क या लकव क खतर ज्यादा है सकूँ।",
"inr.msg.contactNow":"अल्लै आपण क्लिनिक या डाक्टर दगै बात करौ। अगर अघिल कुछ घंट में बात न्हैं है सकी, तो आज्जै नजीक क अस्पताल जाऔ।",
"inr.msg.askAboutTodaysDose":"आजै खुराक क बार में डाक्टर कैं पुछौ। आफी झन बदलौ।",
"inr.msg.strokeSigns":"अगर मुख टेड़ है जो, हात या खुट कमजोर है जो, या बोलि साफ न रो, तो तुरंत 108 में फोन करौ।",
"inr.msg.noPlan":"तुमरि रिपोर्ट सेव है गे। तुमार क्लिनिक ल अल्लै INR सीमा तय न्हैं करि, यैक लिजी ऐप न्हैं बतै सकन कि यो ज्यादा छ या कम। क्लिनिक यकें देखल।",
"inr.msg.pendingVerification":"तुमर क्लिनिक यै रिपोर्ट कि जाँच करल।",
"sym.title":"मैं कसिक महसूस करनऊँ?","sym.intro":"हर सवाल क जवाब हाँ या ना में दियौ। यो बीमारी कि पछ्याण न्हाँ।",
"sym.q.chestPain":"के छाति में पीड़ हुणै?","sym.q.breathless":"के सांस फुलणै?",
"sym.q.palpitations":"के जिकुड़ि भौत तेज या बेढंग धड़कणै?","sym.q.dizziness":"के चक्कर आईं?",
"sym.q.fainted":"के तुम बेहोस हैछा?","sym.q.legSwelling":"के खुटन में सूजन छ?","sym.q.fever":"के जर (बुखार) छ?",
"sym.q.woundProblem":"के ऑपरेशन क घौ में लाली, पीड़ या पाणि/मवाद ऊणौ?",
"sym.q.bleeding":"के कैं बटि अजीब खून आ (मसूड़, नाक, कटी जाग, नीलि निसाण)?",
"sym.q.blackStoolOrBloodUrine":"के काव मल आ या पिसाब में खून आ?",
"sym.q.neuro":"भारी ख्वरपीड़, मुख/हात/खुट में कमजोरी, या बलाण में दिक्कत?",
"sym.level.emergency":"इमरजेंसी: अल्लै तुरंत मदद लियौ।","sym.level.sameDay":"आज्जै आपणि इलाज टीम दगै बात करौ।",
"sym.level.soon":"1-2 दिन भितेर आपणि इलाज टीम कैं बताऔ।",
"sym.level.none":"तुमुल क्वे खतरै लक्षण न्हैं बता। आपणि रोजै देखभाल और दवाइ जारी राखौ।",
"sym.callAmbulance":"अल्लै 108 में फोन करौ या नजीक क अस्पताल जाऔ।",
"sym.doNotWaitForApp":"यै ऐप बटि जवाब क इंतजार झन करौ।",
"sym.ifCannotReach":"अगर आज तुमरि टीम दगै बात न्हैं है सकी, तो नजीक क अस्पताल जाऔ।",
"help.title":"मदद लियौ","help.dontWait":"इमरजेंसी में ऐप में जवाब क इंतजार झन करौ।",
"meds.title":"म्येरि दवाइ","meds.anticoag.title":"म्येरि खून पतल करणी दवाइ",
"meds.doNotChange":"यो खुराक सिर्फ तुमार डाक्टर बदलि सकनी। आफी झन बदलौ।",
"meds.todayQuestion":"के आज तुमुल यो दवाइ खै?","meds.taken":"खै हालि","meds.missed":"छुटि गे",
"meds.missedHelp":"अगर खुराक छुटि जो, तो दुगुण खुराक झन खाऔ। आपण क्लिनिक कैं पुछौ के करण छ।",
"reports.title":"म्येरि रिपोर्ट",
"notif.medicine":"{name} खाणै टैम","notif.inr":"INR जाँच क टैम है गो। खून कि जाँच करौ।",
}

import re
def ph(s): return sorted(re.findall(r'\{(\w+)\}', s))
for code, name, over in [('gbm','Garhwali',gbm),('kfy','Kumaoni',kfy)]:
    unknown = set(over) - set(en)
    assert not unknown, unknown
    for k,v in over.items():
        assert ph(v)==ph(en[k]), (code,k)
    out = {}
    placeholder = []
    for k in en:
        if k == '_meta': continue
        if k in over: out[k] = over[k]
        else:
            out[k] = hi[k]; placeholder.append(k)
    meta = {"language": code, "validated": False,
            "status": f"DRAFT {name}. NOT validated. Requires native-speaker AND clinical validation before any clinical deployment. Keys listed in hindiPlaceholderKeys still contain Hindi text awaiting {name} translation.",
            "dialectKeyCount": len(over), "hindiPlaceholderKeys": placeholder}
    data = {"_meta": meta, **out}
    json.dump(data, open(f'{root}/assets/i18n/{code}.json','w',encoding='utf-8'), ensure_ascii=False, indent=1)
    print(code, 'dialect keys', len(over), 'placeholders', len(placeholder))

# translator worksheet
os.makedirs(f'{root}/docs', exist_ok=True)
g = json.load(open(f'{root}/assets/i18n/gbm.json',encoding='utf-8'))
k = json.load(open(f'{root}/assets/i18n/kfy.json',encoding='utf-8'))
with open(f'{root}/docs/translation_worksheet.csv','w',newline='',encoding='utf-8-sig') as f:
    w = csv.writer(f)
    w.writerow(['key','safety_critical','english','hindi','garhwali_draft','garhwali_is_placeholder','kumaoni_draft','kumaoni_is_placeholder','reviewer_notes'])
    for key in en:
        if key=='_meta': continue
        sc = key.startswith(('inr.msg.','sym.','help.','home.emergency','home.call'))
        w.writerow([key,'YES' if sc else '',en[key],hi[key],g[key],'YES' if key not in gbm else '',k[key],'YES' if key not in kfy else '',''])
print('keys', len(en)-1)
