extends RefCounted
## Голос батюшки Павла: записані репліки, молитва, притчі й повчальні історії (assets/sounds/priest/).
## Те, чого немає в записах, говорить системний голос (Util.speak).

const AudioScript := preload("res://scripts/audio.gd")
const NV := preload("res://scripts/nika_voice.gd")

# короткі репліки: ключ тексту (NV.key) → записи, що звучать одна за одною
const LINES := {
	"бережи рідних і допомагай їм то найкраща молитва": ["priest/pr_berezhy_ridnykh_i_dopomahai_im_to"],
	"брати й сестри любіть одне одного як любить нас господь": ["priest/pr_braty_i_sestry_liubit_odne_odnoho"],
	"дякуйте за хліб щоденний і хліб не переведеться в хаті": ["priest/pr_diakuite_za_khlib_shchodennyi_i_khlib"],
	"милосердя то найкраща молитва": ["priest/pr_myloserdia_to_naikrashcha_molytva"],
	"мир вам і благословення на цей тиждень": ["priest/pr_myr_vam_i_blahoslovennia_na_tsei"],
	"мир вам бабо галю хай береже вас господь": ["priest/pr_myr_vam_babo_haliu_khai_berezhe"],
	"мир вам заходь дитино тут завжди раді": ["priest/pr_myr_vam_zakhod_dytyno_tut_zavzhdy"],
	"мир тобі дитино": ["priest/pr_myr_tobi_dytyno"],
	"не збирайте скарбів на землі збирайте добрі діла": ["priest/pr_ne_zbyraite_skarbiv_na_zemli_zbyraite"],
	"не судіть і вас не судитимуть": ["priest/pr_ne_sudit_i_vas_ne_sudytymut"],
	"у неділю приходь на службу з дідусем і бабусею": ["priest/pr_u_nediliu_prykhod_na_sluzhbu_z"],
	"хто просить тому дайте хто стукає тому відчиніть": ["priest/pr_khto_prosyt_tomu_daite_khto_stukaie"],
	"шануйте батька й матір і буде вам добре на землі": ["priest/pr_shanuite_batka_i_matir_i_bude"],
	"що бажаєш": ["priest/pr_shcho_bazhaiesh"],
	"мир тобі дитино що бажаєш": ["priest/pr_myr_tobi_dytyno", "priest/pr_shcho_bazhaiesh"],
}
# довгі тексти (молитва, притчі, історії): початок тексту → запис; у вікні перед текстом стоїть назва, тому шукаємо всередині
const LONG := [
	["розповідають про мандрівника який дійшов до", "priest/pr_khto_prosyt_tomu_dadut"],   # Коли здається, що виходу немає
	["тривога як туман усе здається страшнішим", "priest/pr_tryvoha_iak_tuman"],   # Як упоратися з тривогою
	["колесо без мастила скрипить і ламається", "priest/pr_koleso_bez_mastyla_skrypyt_i_lamaietsia"],   # Що робити, коли втома долає
	["коли не розумієте одне одного зазвичай", "priest/pr_koly_ne_rozumiiete_odne_odnoho_zazvychai"],   # Як знайти спільну мову з дітьми й батьками
	["прийшли двоє помолитися фарисей став і", "priest/pr_pryishly_dvoie_pomolytysia"],   # Притча про фарисея і митаря
	["гірчичне зерно найменше з усіх зерен", "priest/pr_hirchychne_zerno_naimenshe_z_usikh_zeren"],   # Притча про гірчичне зерно
	["мав пастух сто овець одна заблукала", "priest/pr_mav_pastukh_sto_ovets"],   # Притча про загублену вівцю
	["один мудрий чоловік збудував дім на", "priest/pr_odyn_mudryi_cholovik_zbuduvav_dim_na"],   # Притча про дім на камені
	["вийшов сіяч сіяти одні зерна впали", "priest/pr_vyishov_siiach_siiaty"],   # Притча про сіяча
	["є прості ліки від смутку вдячність", "priest/pr_ie_prosti_liky_vid_smutku_vdiachnist"],   # Про вдячність
	["одного разу ісус прийшов у гості", "priest/pr_odnoho_razu_isus_pryishov_u_hosti"],   # Турбота чи метушня й провина?
	["господар їхав у далеку дорогу й", "priest/pr_hospodar_ikhav_u_daleku_dorohu_i"],   # Притча про таланти
	["був у батька два сини молодший", "priest/pr_buly_u_batka_dva_syny"],   # Притча про блудного сина
	["йшов чоловік з одного міста до", "priest/pr_ne_prokhod_povz"],   # Притча про милосердного самарянина
	["у храмі люди клали в скарбницю", "priest/pr_u_khrami_liudy_klaly_v_skarbnytsiu"],   # Притча про вдовину лепту
	["землероб сіє зерно й не копає", "priest/pr_zemlerob_siie_zerno_i_ne_kopaie"],   # Про терпіння хлібороба
	["один чоловік орав чуже поле й", "priest/pr_odyn_cholovik_orav_chuzhe_pole_i"],   # Притча про скарб у полі
	["образа як камінь у кишені ти", "priest/pr_obraza_iak_kamin_u_kysheni"],   # Як відпустити образу
	["втрата це біль і плакати не", "priest/pr_vtrata_tse_bil_i_plakaty_ne"],   # Коли ми когось втрачаємо
	["мир у хаті не береться сам", "priest/pr_myr_u_khati_ne_beretsia_sam"],   # Як зберігати мир у родині
	["отче наш що єси на небесах", "priest/pr_otche_nash_shcho_iesy_na_nebesakh"],   # Отче наш
]


static func ids_for(text: String) -> Array:
	var k := NV.key(text)
	if k == "":
		return []
	if LINES.has(k):
		return LINES[k]
	var sk := " " + k
	for e in LONG:
		if sk.contains(" " + String(e[0])):
			return [e[1]]
	return []


static func play(text: String) -> bool:
	var a = AudioScript.inst
	if a == null or not is_instance_valid(a):
		return false
	var ids := ids_for(text)
	if ids.is_empty():
		return false
	a.voice(ids)
	return true


static func stop() -> void:
	var a = AudioScript.inst
	if a != null and is_instance_valid(a):
		a.voice([])
