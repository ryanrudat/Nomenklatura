# Digital Leninism — Research Brief (2026-10-17)

Reference material for the near-future redesign
(`docs/plans/NEAR_FUTURE_CONTROL_STATE_DESIGN.md`). It describes how real
party-states, chiefly the PRC, control society with digital tools, so the game's
mechanics rest on how these systems actually work. **None of these real names
appear in game text**: the game uses fictional states and institutions, and
only the mechanisms carry over.

Most figures were checked through searches, but many came from abstracts,
summaries or press copies rather than the full original texts. Treat anything
marked *unverified* or *estimate* that way.

**What the research says overall.** Real party-states don't run one all-seeing
panopticon. They run a stack of overlapping systems:
- each is owned by a different agency;
- they are poorly joined together;
- they need a lot of people to run them.

Control is selective. It goes after collective action and "key persons," and
mostly leaves general grumbling alone. Every tool distorts the information that
reaches the top, and every tool creates problems with the agents who run it.
Xinjiang is the extreme case, not the national norm. Outside showcase cities,
grid management "remains a labor-intensive and low-tech system" (Pei 2021).

---

## 1. Surveillance infrastructure

**Camera networks: Skynet (Tianwang) and Sharp Eyes (Xueliang).**
- *The two programs:*
  - Skynet, from about 2005, is urban police CCTV matched against face watchlists.
  - Sharp Eyes, national from 2015, pushes coverage into villages and folds in private cameras, aiming at full coverage of key public space.
- *How it's built:* Public Security Bureaus buy the systems through integrators such as Hikvision, Dahua and Huawei.
- *The pilot county:* Pingyi, in Shandong, had more than 28,500 cameras by 2016, with at least six in every village. Residents watched live feeds on their TV set-top boxes, which had a button to call the police, so the watching was crowdsourced.
- *Scale:*
  - A NYT/ChinaFile analysis of more than 100,000 procurement bids found that China holds over half of the world's roughly 1 billion cameras.
  - Fujian police systems were estimated to store about 2.5 billion face images.
- *Name collision:* "Sky Net" is also the name of a fugitive-return campaign (§10).
- *Cites:* CSET 2021, https://cset.georgetown.edu/article/chinas-sharp-eyes-program-aims-to-surveil-100-of-public-space/ ; Qian, Mozur et al., NYT 2022, https://www.nytimes.com/2022/06/21/world/asia/china-surveillance-investigation.html

**Police data fusion: Police Cloud and Xinjiang's IJOP.**
- *Police Cloud:* A national Ministry of Public Security project linking ID numbers to medical, shopping, delivery, travel and hotel records. It is built to track activists, petitioners and minorities.
- *IJOP (Xinjiang):*
  - It ingests feeds from checkpoints, Wi-Fi sniffers, ID scans, CCTV and household visits.
  - It flags lawful "abnormal" behavior: avoiding the front door, unusual electricity use, a phone switched off, little contact with neighbors, VPN use.
  - It then pushes "investigative missions" to officers' phone app, and they must report back.
- *One week's output:* A leaked bulletin shows that in one week of June 2017 IJOP flagged 24,412 people in southern Xinjiang.
  - 15,683 were sent to "education and training."
  - 706 were criminally detained.
  - 5,508 were listed as "temporarily unable to be detained." That is a capacity limit.
- *Cites:* HRW 2017, https://www.hrw.org/news/2017/11/19/china-police-big-data-systems-violate-privacy-target-dissent ; HRW 2019, https://www.hrw.org/report/2019/05/01/chinas-algorithms-repression/reverse-engineering-xinjiang-police-mass ; ICIJ China Cables 2019, https://www.icij.org/investigations/china-cables/

**Phone checks and spyware.**
- *At the Xinjiang border:* Guards installed the "Fengcai" app on visitors' Android phones. It copies texts, contacts, call logs and calendars, and scans for more than 73,000 flagged files, including Quran recitations and a Dalai Lama photo. iPhones were plugged into handheld readers instead.
- *After the November 2022 protests:*
  - Police searched commuters' phones at transit hubs for Telegram, Twitter and Instagram.
  - They phoned people who had attended and told them to report to the station.
  - Lawyers suspected that location data from cell towers and health-code scans was used to find them.
- *Cites:* MIT Technology Review 2019 (on the joint NYT/Guardian/Motherboard investigation), https://www.technologyreview.com/2019/07/02/134307/chinese-border-guards-are-putting-a-surveillance-app-on-tourists-phones/ ; AFP 2022 via Channels TV, https://www.channelstv.com/2022/12/01/china-police-deploy-high-tech-tools-to-crush-protests/amp/

**Real-name registration.**
- *What it covers:* SIM cards, internet accounts, train and plane tickets, and hotel check-ins are all keyed to the national ID number.
- *Online:* The rule is "real name at the back end, voluntary at the front": users may post under a pseudonym, but the platform knows who they are.
- *Since December 1, 2019:* buying a new SIM requires a face scan.
- *Why it matters:* This is the join key that makes every other layer linkable. Anonymity becomes a licensed exception.
- *Cite:* TechNode 2019, https://technode.com/2019/12/02/china-facial-recognition-sim-card

**Wi-Fi and IMSI sniffers.**
- *How they work:* Devices at checkpoints, in "data doors" and in public places log the hardware identifiers of passing phones and tie them to faces and IDs.
- *Example:* The NYT found phone trackers "everywhere." One contract matched train-ticket purchases against drug offenders' records and flagged anyone who visited more than three districts in a day.
- *Cites:* HRW 2018, https://www.hrw.org/news/2018/02/26/china-big-data-fuels-crackdown-minority-region ; NYT 2022 (above)

**Biometrics.**
- *Xinjiang:* The 2017 "Physicals for All" program collected DNA, iris scans, blood types and fingerprints from residents aged 12–65. Xinhua reported 18.8 million participants. Police collected some of the data and health workers the rest. Refusing could be read as a "thought problem."
- *Nationwide DNA:* Since late 2017, police have sought male-line (Y-chromosome) DNA from an estimated 35–70 million men, about 5–10% of the male population. Linked to family trees the police build, one sample can identify a whole lineage. The database likely holds more than 100 million profiles.
- *Voice and gait:* Police are also collecting voiceprints (NYT 2022). Gait recognition is marketed, but how well it works is unverified.
- *Cites:* HRW 2017, https://www.hrw.org/news/2017/12/13/china-minority-region-collects-dna-millions ; ASPI 2020, https://www.aspistrategist.org.au/genomic-surveillance-inside-chinas-dna-dragnet/

**"City Brain" smart-city platforms.**
- *What it is:* Alibaba's 2016 platform in Hangzhou fuses intersection video and GPS data, and coordinates more than 1,000 traffic signals.
- *Claimed results:* Traffic speeds up about 15%, and Hangzhou fell in congestion rankings. These claims come from Alibaba and officials and have not been independently evaluated.
- *Dual use:* The same data-fusion layer serves the police.
- *Cite:* CNN 2019, https://edition.cnn.com/2019/01/15/tech/alibaba-city-brain-hangzhou

**COVID health codes.**
- *What they were:* Green, yellow or red QR codes in Alipay and WeChat that gated transport, buildings and work from 2020 to 2022.
- *Police link:* Alipay's code contained a function called "reportInfoAndLocationToPolice" that sent the user's location and an ID code to a server. Police were partners in building it.
- *Misuse:* In June 2022 Zhengzhou officials turned 1,317 rural-bank depositors' codes red to stop them protesting over frozen deposits. After a public outcry, five officials were punished.
- *Mission creep:* In 2020 Hangzhou proposed a permanent code with lifestyle points. Walking 15,000 steps added 5 points; 200 ml of baijiu cost 1.5; five cigarettes cost 3. In a Weibo poll, 86% of about 6,600 voters opposed it.
- *Cites:* Mozur et al., NYT 2020, https://www.nytimes.com/2020/03/01/business/china-coronavirus-surveillance.html ; Sixth Tone 2022, https://www.sixthtone.com/news/1010627 ; Sixth Tone 2020, https://sixthtone.com/news/1005703

**Digital currency (e-CNY) and payments.**
- *Design:* The central bank calls it "controllable anonymity."
  - Small payments are hidden from merchants; large ones are traceable.
  - Wallets are tiered by identity verification.
  - The central bank runs data centers for "big data analysis."
- *Adoption is modest:* about 230 million personal wallets and ¥16.7 trillion in cumulative transactions by November 2025.
- *The pull toward identification:* From January 2026, banks may pay interest on verified wallets but not on the anonymous tier.
- *Where payment surveillance actually happens today:* mostly through Alipay and WeChat Pay records.
- *Cites:* Stanford Law 2021, https://law.stanford.edu/2021/04/06/background-and-implications-of-chinas-central-bank-digital-currency-e-cny/ ; Caixin 2025, https://www.caixinglobal.com/2025-12-29/china-to-allow-interest-on-digital-yuan-in-major-overhaul-102398302.html

**Travel and residence control.**
- *Hukou:* Household registration ties public services to the person's registered home. ID cards are scanned at hotels and stations.
- *Exit bans:*
  - At least 15 laws authorize them.
  - Safeguard Defenders estimates "at least tens of thousands" of people are under exit bans at any time. Ethnicity-based bans, "in the millions," are counted separately.
  - Mentions in the Supreme People's Court database rose from under 5,000 in 2016 to 39,000 in 2020.
- *Passports:*
  - In 2016 Xinjiang recalled passports across the region "for safekeeping."
  - Teachers, civil servants and state-company staff must hand in their passports and get approval to travel. This widened after COVID.
- *Cites:* Al Jazeera 2023 (on the Safeguard Defenders report), https://www.aljazeera.com/news/2023/5/2/china-steps-up-use-of-exit-bans-against-government-critics ; HRW 2016, https://www.hrw.org/news/2016/11/21/china-passports-arbitrarily-recalled-xinjiang ; RFA 2018, https://www.rfa.org/english/news/china/teachers-passports-10022018133856.html

*Game hook:* Make each layer a separate investment. Joining layers ("data
integration") should be its own costly upgrade, because "data islands" are the
norm.

---

## 2. Grid management (wanggehua) and neighborhood committees

- **Grid size.** A basic grid covers about 1,000 residents, or 300–500 households.
  - Jiangsu sets urban grids at 300–500 households and rural grids at 300.
  - Chengdu's grids average about 1,400 residents.
- **Staffing.**
  - Jiangsu has 300,000 grid workers for 120,000 grids; Zhejiang has 330,000 for 61,000.
  - A full build-out at one worker per 1,000 residents would need about 1.4 million full-timers.
  - A press estimate of about 4.5 million (Apple Daily, 2021) likely counts part-timers.
- **Duties.**
  - Register residents and rental housing, and track their "dynamic movement."
  - Monitor "key groups": petitioners, ex-convicts, drug users, people in community correction.
  - Report disputes and "unexpected incidents."
  - Meet quotas. Pingluo, in Ningxia, requires at least 10 home visits and one incident report a week, plus daily visits to key petitioners.
  - Volunteer grid informants supplement the paid workers.
- **Offline–online link.** Reports go by app into district and city platforms.
  - Shanghai's Jing'an district gives workers Bluetooth wristbands that log patrol routes.
  - Beijing's Haidian district links its grids to facial recognition and resident reporting apps.
- **Costs.** Localities pay; there is no central funding.
  - Hebei spends ¥6.1 billion a year, and its workers earn about ¥1,500 a month.
  - Pei estimates ¥50 billion a year nationally, about 4% of local public-security spending.
- **Failure modes.**
  - Poor areas relabel existing staff as grid workers.
  - Turnover is high, and workers have no clear legal authority.
  - Evaluations reward report volume, so busywork piles up. One study found 90% of rural reports were trivial or useless.
- **COVID role.** Grid workers ran mass PCR testing and sealed doors during zero-COVID.
- **The Xinjiang variant.** Chen Quanguo's "convenience police stations," first built in Tibet (161 in Lhasa by 2012), were placed every few hundred meters in Xinjiang. In 2016 Xinjiang advertised 31,687 security jobs.
- *Cites:* Pei, China Leadership Monitor 2021, https://prcleader.org/pei-grid-management ; Made in China Journal 2023, https://madeinchinajournal.com/2023/06/20/grid-managers-the-moral-logic-of-guan-and-state-society-dynamics-in-china/ ; Zenz & Leibold, Jamestown 2017, https://jamestown.org/program/xinjiangs-rapidly-evolving-security-state/

*Game hook:* Grid density buys information but costs local budget. A quota
setting trades the volume of data against its quality.

---

## 3. Social credit: what exists versus the myth

**What actually exists:**
1. **Corporate social credit:** unified company credit codes, regulatory ratings, red and black lists, and "joint punishment" across agencies.
2. **The court blacklist of "dishonest judgment defaulters":** people who can pay a court judgment but don't. From October 2013 to December 2018 it blocked 17.4 million flight purchases and 5.47 million high-speed-rail purchases. About 60 agencies coordinate restrictions on things like holding office, investing and buying property.
3. **Sectoral blacklists.**
4. **Local pilot point schemes.** In Rongcheng everyone starts at 1,000 points. A traffic violation costs 5 points and a city award adds 30, with tiers from AAA to D. Much of it was run on paper.

**The myth:** There is no single national score for individuals. Pilot schemes
that went beyond legal compliance were dropped or made voluntary. The whole
thing is a fragmented "system of systems."

**Public opinion:** In a 2018 online survey, 80% approved and only 7% knew they
were in a government pilot. Respondents saw it as fixing fraud and food-safety
trust problems.

**Recent policy:**
- The 2022 draft Social Credit Law has stalled.
- A March 2025 Party directive makes "Credit China" the single platform for public credit disclosures.
- Formal credit-repair rules take effect in April 2026.
- In December 2025 the central bank announced a one-time wipe of overdue personal debts of up to ¥10,000 if they are repaid in full. Credit repair is itself a policy lever.

*Cites:* MERICS 2021/22, https://www.merics.org/en/report/chinas-social-credit-system-2021-fragmentation-towards-integration ; China Daily 2019, https://www.chinaservicesinfo.com/s/201901/23/WS5c4808ba498e27e33803774b/top-court-vows-more-pressure-on-defaulters.html ; Mistreanu, Foreign Policy 2018, https://foreignpolicy.com/2018/04/03/life-inside-chinas-social-credit-laboratory/ ; Kostka 2019 (via MERICS), https://merics.org/de/kommentar/chinas-social-credit-systems-are-highly-popular-now ; CMS 2025, https://cms.law/en/chn/legal-updates/corporate-reputation-in-china-regulatory-update-of-the-credit-repair-mechanism-under-china-s-corporate-social-credit-system ; Daum, China Law Translate, https://www.chinalawtranslate.com/en/social-credit-articles/

---

## 4. Internet and information control

**The Great Firewall.**
- *Methods:* DNS poisoning, IP blocking, keyword and domain filtering, and active probing of suspected proxies.
- *Since November 2021:* It passively detects and blocks fully encrypted proxy traffic (Shadowsocks, VMess, obfs4) in real time, using statistical guesses about the traffic. The state accepts the false positives.
- *Cite:* Wu et al., USENIX Security 2023, https://www.usenix.org/conference/usenixsecurity23/presentation/wu-mingshi

**Platform self-censorship.**
- *Who does it:* Firms carry legal "main responsibility" for their content. They run keyword lists, image filters and human review teams.
- *How the state enforces it:* The Cyberspace Administration summons executives and fines firms. It fined Weibo 44 times between January and November 2021.
- *Cite:* The Wire China 2022, https://www.thewirechina.com/2022/05/22/chinas-golden-share-tech-grab/

**What gets deleted.**
- Criticism of leaders and policies often survives.
- Posts with *collective-action potential* are deleted, whether they are for or against the government.
- A 2014 experiment published in *Science* confirmed this.
- *Cite:* King, Pan & Roberts, APSR 2013, https://doi.org/10.1017/S0003055413000014

**Friction, fear and flooding (Roberts).**
- *Fear:* visible punishment for a few targets.
- *Friction:* small costs, such as blocks, slow loading and burial in search results, that most people won't bother to get around.
- *Flooding:* mass-produced content that drowns out everything else.
- Censorship works like a tax even though it is porous.
- *Cite:* Roberts, *Censored*, Princeton 2018, https://press.princeton.edu/books/hardcover/9780691178868/censored

**Fabricated comments (the "50 cent party").**
- Leaked emails from a local propaganda office suggest about 448 million posts a year, written by government employees as part of their regular jobs.
- The posts cheerlead and distract. They spike around sensitive moments and avoid arguing.
- **Myth:** that commenters are paid 50 cents a post, and that there are 2 million of them. Neither is verified.
- *Cite:* King, Pan & Roberts, APSR 2017, https://doi.org/10.1017/S0003055417000144

**Paid commenters versus volunteer nationalists.** Self-motivated regime
defenders (the "voluntary fifty-cent army") are more credible than paid staff
but harder to control (see §5).
- *Cite:* Han, China Quarterly 2015, https://www.cambridge.org/core/journals/china-quarterly/article/abs/defending-the-authoritarian-regime-online-chinas-voluntary-fiftycent-army/1770B27AFA2FCD7AD5E773157A49B934

**VPN tolerance as a pressure valve.**
- *Low demand:* About 1,800 Beijing students were given free VPNs for 18 months. Few used them for foreign news unless nudged with paid quizzes; once nudged, their knowledge and attitudes changed persistently. Because demand is low, friction alone is usually enough. *Cite:* Chen & Yang, AER 2019, https://doi.org/10.1257/aer.20171765
- *Backfire:* The sudden 2014 Instagram block pushed millions onto VPNs. Those users then joined Twitter and Facebook and went on to view political content. *Cite:* Hobbs & Roberts, APSR 2018, https://doi.org/10.1017/S0003055418000084

**Rumor rules.**
- *The threshold:* A 2013 judicial interpretation makes online defamation "serious," punishable by up to three years, if the post is viewed 5,000 times or reposted 500 times. *Cite:* HRW 2013, https://www.hrw.org/news/2013/09/13/china-draconian-legal-interpretation-threatens-online-freedom
- *Use against whistleblowers:* The "rumor" label has been applied to people like the doctor Li Wenliang in 2020.
- *Effect on trust:*
  - Rumors erode trust, and official rebuttals only partly repair it. *Cite:* Huang, BJPolS 2017, https://doi.org/10.1017/S0007123415000253
  - When "fake news" later proves true, the government loses credibility. *Cite:* Huang & Wang, CPS 2021.

---

## 5. Propaganda

**Propaganda as signaling.**
- Citizens aren't necessarily persuaded. Heavy propaganda shows that the state can afford total control of the message, and that deters dissent. *Cite:* Huang, "Propaganda as Signaling," Comparative Politics 47(4), 2015
- Heavy-handed "hard" propaganda signals power but can lower the regime's appeal (Huang, JOP 2018).
- Entertainment-style "soft" propaganda may persuade more (Mattingly & Yao, CPS 2022), though later studies dispute this.

**Patriotic education.**
- The 2004–2010 textbook reform shifted students toward:
  - more positive views of how China is governed;
  - more skepticism of free markets;
  - different views on democracy.
  The evidence is a survey of about 2,000 Peking University students. *Cite:* Cantoni, Chen, Yang, Yuchtman & Zhang, JPE 2017, https://papers.ssrn.com/abstract=2436720
- The Patriotic Education Law, in force from January 1, 2024, extends this into families and daily life. *Cite:* NPC Observer, https://npcobserver.com/legislation/patriotic-education-law/

**Nationalism as a tool, and its risks.**
- Allowing anti-foreign protest signals resolve and ties the government's hands in negotiations. Repressing it signals reassurance.
- Anti-Japan protests were tolerated in 1985, 2005 and 2012, and banned in 1990 and 1996.
- The risk is that the protests turn against the government. *Cite:* Weiss, *Powerful Patriots*, OUP 2014, https://www.jessicachenweiss.com/powerful-patriots.html
- During Pelosi's 2022 visit to Taiwan, censors deleted posts calling Beijing's response too weak. *Cite:* Axios 2022, https://www.axios.com/2022/08/09/china-taiwan-tensions-reactions-pelosi

**The "Xuexi Qiangguo" study app (2019).**
- *What it is:* Built by Alibaba. Users earn points for reading, watching videos and taking quizzes, and work units post leaderboards. The government claims more than 100 million users.
- *Security audit:* Cure53 found:
  - code resembling a backdoor that can run commands with superuser privileges;
  - scanning for 960 other apps;
  - daily log uploads.
  The auditors found no evidence the backdoor was used.
- *Cite:* Open Technology Fund 2019, https://www.opentech.fund/news/studying-study-the-great-nation/

**"Positive energy."** Content rules from 2020 require platforms to give
"positive energy" prominence and to push "negative" content down. Control moves
from deleting content to ranking it. (Translation at chinalawtranslate.com.)

---

## 6. Co-optation and the economy of control

**Surveillance substitutes for co-optation.** In Chinese counties, surveillance
raised public-security spending and arrests of activists, and cut spending on
public goods. Targeted repression replaces broad handouts, and citizens end up
worse off.
- *Cite:* Xu, AJPS 2021, https://collaborate.princeton.edu/en/publications/to-repress-or-to-co-opt-authoritarian-control-in-the-age-of-digit/

**The "stability maintenance" budget.**
- In 2011, planned spending on police, state security, courts and prisons (¥624.4 billion) exceeded the military budget (¥601.1 billion). The total stopped being published in 2014.
- **Nuance (Greitens):**
  - From 1992 to 2012 the security share of spending did not rise.
  - It is not high by international standards.
  - The line item includes non-security spending.
  - Poor localities struggle to fund coercion.
  *Cite:* Greitens, China Quarterly 2017, https://www.cambridge.org/core/product/FDC08F840E3479EDD5FE0BA1BEAA44A1
- Xinjiang's security spending rose from ¥30.05 billion in 2016 to ¥57.95 billion in 2017 (+92.8%). *Cite:* Zenz, Jamestown 2018, https://jamestown.org/program/chinas-domestic-security-spending-analysis-available-data/

**The surveillance-industrial complex ("AI-tocracy").**
- *The loop:* Local unrest leads police to buy more facial-recognition AI, which reduces later unrest. The contracted firms then produce more commercial software and export more. Repression subsidizes innovation. *Cite:* Beraja, Kao, Yang & Yuchtman, QJE 2023, https://doi.org/10.1093/qje/qjad012
- *Exports:*
  - At least 75 countries use AI surveillance, with Chinese firms as major suppliers. *Cite:* Carnegie/Feldstein 2019, https://carnegieendowment.org/2019/09/17/global-expansion-of-ai-surveillance-pub-79847
  - Autocracies and weak democracies import Chinese surveillance AI disproportionately, especially in years of unrest. *Cite:* NBER w31676, https://www.nber.org/papers/w31676

**Party control of tech firms.**
- *Golden shares:* A state-linked entity tied to the internet regulator holds 1% of Beijing ByteDance (from April 2021), with a board seat. A similar 1% stake in Weibo's domestic unit dates to 2020.
- *Party cells:* A 2018 survey found Party organizations in 48.3% of private firms. Another reading of official statistics puts it near 7%, so the figure is contested. *Cite:* MacroPolo 2020, https://macropolo.org/party-committees-private-sector-china/
- *The 2020–21 crackdown:*
  - Ant Group's $34.5 billion IPO was halted in November 2020.
  - Alibaba was fined ¥18.23 billion in April 2021. *Cite:* Caixin 2021, https://www.caixinglobal.com/2021-04-10/alibaba-fined-28-billion-in-landmark-china-antitrust-ruling-101688439.html
  - Didi was put under cybersecurity review after its 2021 US listing and fined about ¥8 billion in 2022. (This figure is from memory and was not confirmed in this search.)
- *Lesson:* Tech firms are both contractors and potential rival power centers.

---

## 7. Consultative and responsive authoritarianism

**Online requests to local government.**
- Researchers sent online requests to 2,103 county governments. About a third responded.
- Threatening collective action, or threatening to complain to higher levels, raised response rates. Claiming long Party membership did not.
- *Cite:* Chen, Pan & Xu, AJPS 2016, https://doi.org/10.1111/ajps.12207

**Mayor's mailboxes.**
- A national audit of more than 1,200 appeals found responsiveness comparable to similar institutions in democracies.
- Responsiveness was higher where incomes were higher and where social conflict was more intense.
- Requests with Muslim-sounding names were 33% less likely to get help.
- *Cites:* Distelhorst & Hou, JOP 2017, https://dspace.mit.edu/handle/1721.1/120799 ; QJPS 2014, https://doi.org/10.1561/100.00013110

**"Representation within bounds."** Legislators and public consultations are
encouraged to reflect citizens' needs, but only on non-sensitive topics.
- *Cite:* Truex, *Making Autocracy Work*, Cambridge 2016, https://www.cambridge.org/core/books/making-autocracy-work/57BB75703B01DB41446C2C4E052B74CF

**Welfare reshaped around stability.**
- The main urban welfare program (dibao) was redirected toward stability ("seepage").
- It sends benefits plus monitoring to people seen as threats, at the expense of ordinary poor people. This can backfire.
- *Cite:* Pan, *Welfare for Autocrats*, OUP 2020, https://academic.oup.com/book/32114

**Petitioning (xinfang).** Localities are ranked on how many petitioners reach
higher levels. This drives the interception of petitioners and extralegal
"black jails" (HRW 2009, "An Alleyway in Hell," at hrw.org; the exact link was
not confirmed).

*Game hook:* Responsiveness is a dial. It produces information and goodwill, but
it also teaches citizens that threatening protest works.

---

## 8. Preference falsification and how it is measured

**Theory.**
- *Kuran:* People hide what they privately think. Because each person has a different threshold for going public, regimes can collapse "out of nowhere." *Cite:* Kuran, World Politics 1991, https://doi.org/10.2307/2010422
- *Wintrobe's dictator's dilemma:* More repression means less reliable information about real support. That breeds paranoia, which breeds more repression. *Cite:* Wintrobe, *The Political Economy of Dictatorship*, Cambridge 1998.

**Measurement in China.**
- *List experiments* let respondents hide their individual answers.
  - Direct questions show over 90% support; list experiments show 50–70%, a gap of up to 28.5 points.
  - Asked directly, only 8% cite fear as a reason not to protest. Under the list method, about 40% do.
  - The authors call these figures an upper bound.
  - *Cite:* Carter, Carter & Schick, China Quarterly 2024, https://cddrl.fsi.stanford.edu/node/35776
- An earlier study found a gap of 16–22 points (Robinson & Tannenberg, https://www.v-dem.Net/media/publications/v-dem_working_paper_2018_66.pdf).
- A meta-analysis reportedly puts the average gap across autocracies at about 14 points. Which study that is was not confirmed.
- *Repression widens the gap:* After a 2006 purge in Shanghai, expressed support rose while actual support fell. Signals of repression increase falsification. *Cite:* Jiang & Yang, CPS 2016, https://doi.org/10.1177/0010414015626450

*Game hook:* Keep two hidden variables, real support and expressed support.
Every repressive act widens the gap between them and lowers the quality of the
player's intelligence.

---

## 9. Repression of cadres

**Discipline inspection.**
- The Party's discipline commission (CCDI) filed 4.648 million cases from 2012 to 2022.
- It punished about 25,000 bureau-level and more than 182,000 county-level officials.
- Since 2018, a supervision law extends coverage to all public employees, with a custody procedure called "liuzhi."
- *Cite:* CGTN 2022, https://news.cgtn.com/news/2022-11-17/Why-is-rigorous-self-governance-a-priority-for-the-CPC--1f0NjR0NToY/index.html

**Big-data anti-corruption.** The "Zero Trust" system cross-checked more than
150 databases and reportedly flagged 8,721 officials in 30 counties. Reports
that it was shelved because officials disliked it are disputed.
- *Cite:* SCMP 2019, https://www.scmp.com/news/china/science/article/2184857/chinas-corruption-busting-ai-system-zero-trust-being-turned-being

**Cadre evaluation.** Since the 1990s, evaluation targets have made local
officials hypersensitive to unrest. "Stability" is a veto item: one mass
incident can wipe out a cadre's record.
- *Cite:* Wang & Minzner, China Quarterly 2015, https://yuhuawang.scholars.harvard.edu/publications/rise-security-state

**Data falsification.**
- The gap between reported GDP growth and electricity growth widens in years of leadership turnover. *Cite:* Wallace, BJPolS 2016, https://www.cambridge.org/core/product/3A9711B9C9A38CCFD7C31AD5D90344FA
- Confessed cases:
  - Liaoning faked fiscal data for 2011–14, inflating it by about 20%.
  - Inner Mongolia's 2016 industrial output was inflated 40%.
  - Tianjin Binhai's 2016 GDP was cut from about ¥1 trillion to about ¥665 billion.
  - *Cite:* Caixin 2018, https://www.caixinglobal.com/2018-01-17/officials-come-clean-about-cooking-the-books-101199145.html
- Satellite night-light data suggest autocracies overstate growth by about 35%. *Cite:* Martinez, JPE 2022, https://doi.org/10.1086/720458

---

## 10. Transnational repression

**Overseas "police stations."**
- Safeguard Defenders counted 54 in 2022, then 102 in 53 countries in 2023. They were used to pressure people abroad to "persuade to return."
- **Caveats:**
  - AP reporters who visited some of the listed addresses found ordinary businesses with no visible police activity.
  - The Netherlands ordered the stations closed.
- In New York, Chen Jinping pleaded guilty in December 2024 to acting as a PRC agent at a Manhattan station run for the Ministry of Public Security.
- *Cites:* PBS/AP 2022, https://www.pbs.org/newshour/world/china-accused-of-creating-overseas-police-stations-to-target-dissidents ; US DOJ 2024, https://www.justice.gov/usao-edny/pr/new-york-city-resident-pleads-guilty-operating-secret-police-station-chinese

**Scale.** Freedom House's 2023 report counts 253 direct physical incidents by
China, 30% of the 854 recorded worldwide since 2014. A 2025 update puts China's
share at 22%.

**Fugitive campaigns ("Fox Hunt," "Sky Net").** Anti-corruption drives to bring
fugitives home blur into pressure on their relatives in China.

**Interpol.**
- Uyghur activist Idris Hasan was arrested in Morocco in 2021 on a Chinese red notice. Interpol suspended the notice, but a Moroccan court still approved his extradition. He was released in February 2025 after 43 months.
- Irony: Interpol's own president, Meng Hongwei, was detained in China in 2018.
- *Cite:* HRW 2022, https://www.hrw.org/news/2022/07/19/morocco-uyghur-activist-risk-extradition

---

## 11. Plausible near-future extensions

**Emotion recognition.** Chinese firms sell it to police and schools, but the
science is weak: facial configurations don't reliably map to emotions. In the
game, it works as a *pretext*, not an oracle.
- *Cites:* Article 19 2021, https://www.article19.org/wp-content/uploads/2021/01/ER-Tech-China-Report.pdf ; Barrett et al. 2019, https://pmc.ncbi.nlm.nih.gov/articles/PMC6640856/

**Predictive policing.**
- *The Karakax List:* A leaked list gives reasons for detaining 311 people. Birth-policy violations are the most common; then veils, beards, passport applications, relatives abroad, and simply being "untrustworthy." *Cite:* Zenz, Journal of Political Risk 2020, https://www.jpolrisk.com/?p=2545
- *"Uyghur alarms":* A 2018 Huawei/Megvii test document describes them. The companies call it a test that was never deployed. *Cite:* IPVM 2020, https://ipvm.com/reports/huawei-megvii-uygur
- *Inflow warning model:* OpenAI reported in October 2025 that a China-linked user asked for help drafting a "High-Risk Uyghur-Related Inflow Warning Model" that compares transport bookings with police records. *Cite:* Engadget 2025, https://engadget.com/ai/openai-has-disrupted-more-chinese-accounts-using-chatgpt-to-create-social-media-surveillance-tools-142538093.html

**Censorship in AI chatbots (LLMs).**
- *Rules:* Generative-AI rules in force since August 2023 require "core socialist values." A February 2024 technical standard sets security tests. *Cite:* CSET translation, https://cset.georgetown.edu/wp-content/uploads/t0588_generative_AI_safety_EN.pdf
- *Reported thresholds (unverified):* a 2025 national standard reportedly requires at least 10,000 blocked keywords, at least 2,000 test questions, and refusal on at least 95% of the questions that must be refused.
- *Training data:* A leaked set of about 133,000 examples for training an AI to flag content covered complaints about rural poverty, police extortion, and Taiwan (more than 15,000 mentions). An AI can catch irony and euphemism that keyword lists miss. *Cite:* TechCrunch 2025, https://techcrunch.com/?p=2983783

**AI propaganda and deepfakes.**
- *GoLaxy:* Leaked documents describe AI personas used around Hong Kong and Taiwan, and profiles of 117 members of Congress. The documents are unauthenticated and the firm denies the claims. *Cite:* Axios 2025, https://www.axios.com/2025/08/22/ai-disinformation-china-golaxy-vanderbilt
- *Spamouflage:* Meta's 2023 takedown removed 7,704 Facebook accounts, its biggest ever, but the operation drew little real engagement. *Cite:* AFP/Times of Israel 2023, https://www.timesofisrael.com/meta-takes-down-chinese-spamouflage-disinformation-mega-campaign/
- *Synthetic news anchors:* Graphika (2023) documented AI-generated "Wolf News" anchors.
- *Lesson:* Scale is cheap; persuasion is not proven.

**Digital ID consolidation.** Since July 15, 2025, a voluntary national online ID
app, run by the police ministry and the internet regulator, gives users a
random "network number." Platforms see less, but the state sees everything in
one place.
- *Cite:* SCMP 2025, https://www.scmp.com/tech/tech-trends/article/3318302/china-rolls-out-voluntary-cyber-id-system-amid-concerns-over-privacy-censorship

**Programmable money.** e-CNY smart contracts and interest tiers (see §1).

**Drones.** Bird-mimicking police drones were reported in 2018. Confidence is
low; no source was confirmed.

**Brain-computer interfaces and neural data.**
- In 2018 there were reports of EEG "emotion helmets" for workers, with dubious claims about profits. *Cites:* SCMP 2018, https://www.scmp.com/news/china/society/article/2143899/forget-facebook-leak-china-mining-data-directly-workers-brains ; MIT TR skepticism, https://www.technologyreview.com/2018/04/30/143155/with-brain-scanning-hats-china-signals-it-has-no-interest-in-workers-privacy/
- A 2025 plan from seven agencies targets clinical use of brain-computer interfaces by 2027 and national champions by 2030. *Cite:* MERICS 2025, https://merics.org/en/merics-briefs/manufacturing-metrology-brain-machine-tech-tackling-talent-shortages
- No rule specific to neural data was found.

---

## 12. Failure modes and blowback

**Data overload and false positives.**
- IJOP flags lawful behavior, and detention capacity runs out (the 5,508 "unable to be detained").
- 90% of rural grid reports are trivial.
- Systems sit on unconnected "data islands."

**Leaks.** The archive itself is an attack surface.
- In 2022 a hacker claimed to be selling about 1 billion Shanghai police records (23 TB). The claim is unverified, but parts of the sample checked out. *Cite:* NBC 2022, https://www.nbcnews.com/tech/security/hacker-claims-stolen-1-bln-records-chinese-citizens-police-rcna36658
- The Xinjiang Police Files were also hacked and published in 2022.

**Gaming metrics.** Local agents inflate both growth and "stability" numbers (see §9).

**Overreach and reversal (zero-COVID).**
- The Urumqi fire on November 24, 2022 set off protests in several cities, with demonstrators holding blank A4 sheets.
- Zero-COVID was dropped abruptly on December 7. Protesters were then tracked down one by one.
- Cost of mass testing:
  - estimated at up to ¥1.7 trillion a year, about 1.3–1.5% of GDP, mostly paid by local governments;
  - from April to June 2022, localities spent ¥174.6 billion on 10.8 billion tests.
- *Cites:* SCMP 2022, https://amp.scmp.com/economy/china-economy/article/3176502/china-coronavirus-mass-testing-push-could-cost-17-trillion ; CHRD 2022, https://www.nchrd.org/2022/12/china-must-end-reprisals-against-protestors-investigate-urumqi-fire-free-detainees/

**Information cascades.** In Leipzig in 1989, what mattered was turnout above
expectations, not raw numbers. Once enough hidden dissent becomes visible,
regimes fall. This is why censorship focuses on coordination.
- *Cite:* Lohmann, World Politics 1994, https://www.cambridge.org/core/journals/world-politics/article/dynamics-of-informational-cascades-the-monday-demonstrations-in-leipzig-east-germany-198991/2ED97676F689092E4DDD1F61418F20B9

**The guardian problem.**
- *Svolik's "moral hazard":* The forces strong enough to repress the masses are strong enough to threaten the ruler. *Cite:* Svolik 2012, https://www.cambridge.org/core/books/politics-of-authoritarian-rule/moral-hazard-in-authoritarian-repression-and-the-origins-of-military-dictatorships/1A2ABC08CB09675CEE8237594F820DA6
- *Greitens:* Rulers either split the security apparatus to guard against coups or unify it to fight popular unrest. The two goals trade off. *Cite:* Greitens, *Dictators and Their Secret Police*, 2016, https://www.cambridge.org/core/books/dictators-and-their-secret-police/A64DF557460206D99FC1F34284257EFA
- Cases:
  - Former security chief Zhou Yongkang was sentenced to life in 2015. *Cite:* Caixin, https://www.caixinglobal.com/2015-06-11/in-depth-ex-security-boss-zhou-yongkang-jailed-for-life-by-tianjin-court-101012409.html
  - Vice police minister Sun Lijun, accused of leading a "political clique," and ex-justice minister Fu Zhenghua both got suspended death sentences in 2022.
  - In the 2020–22 purge campaign of police and courts ("scrape the poison off the bone"), 12,576 officials had "surrendered" by June 2021.

**Other backfire.**
- The Instagram block pushed users onto VPNs.
- Nationalists turned on Beijing for being too weak.
- "Rumors" later proved true.
- The Henan officials were punished. The center disciplines misuse when it causes embarrassment.

---

## Myths to keep out of the game

- **A single national citizen score.** It doesn't exist (§3).
- **Paid commenters earning 50 cents a post, 2 million of them.** Unsupported (§4).
- **Emotion recognition or brain reading that works.** The science is weak (§11).
- **"The security budget exceeds defense" proves overwhelming capacity.** This over-reads the figure (§6).
- **Every listed overseas "police station" is an active operation.** Some are not (§10).
- **A seamless, all-seeing system.** The real thing is fragmented and labor-heavy (§1–2).

## Design takeaways

1. **Hidden variables:** real support, expressed support, and the quality of the regime's information.
2. **Four costs for every tool:**
   - a fiscal cost;
   - a cost to information quality;
   - a risk that agents game or misuse it;
   - a risk of backlash.
3. **Repress or co-opt:** targeted repression should replace universal benefits (Xu).
4. **The guardian is a rival:** the security chief should gain leverage the more the player relies on them.
5. **Cascade thresholds:** censoring coordination should be the most valuable lever, and the most fragile.
