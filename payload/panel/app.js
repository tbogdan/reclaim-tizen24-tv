(function () {
    Volt.pakages = {
        instances: {},
        modules: {}
    };
    //Volt.BASE_PATH = 'http://10.89.5.119:8080/'; // In case server environment
    Volt.BASE_PATH = 'file://';
    Volt.require = function (path) {
        if (Volt.pakages.instances[path]) {
            return Volt.pakages.instances[path];
        } else if (Volt.pakages.modules[path]) {
            Volt.pakages.instances[path] = new Volt.pakages.modules[path]()._exports;
            return Volt.pakages.instances[path];
        } else {
            if(Volt.requireNoContext) { //Null Check.
                return Volt.requireNoContext(Volt.browser ? path : Volt.BASE_PATH + path);
            } else {
                return require(Volt.browser ? path : Volt.BASE_PATH + path);
            }
        }
    };
})();
////////////////////////////////////////////////////////////////////////////////
//// APP CONFIG
////////////////////////////////////////////////////////////////////////////////
// Change the config when merging to [INT]
Volt.__INT__ = true; // Uncomment this when merging from [FET] to [INT]
Volt.AppsVersion = "A-AQUAGDSP-0130"; // Update this when merging from [FET] to [INT]
//##############################################################################
//Volt.__DEBUG__ = true;
//Volt.__SIM_STORAGE_FULL__ = true;
//Volt.__SIM_UPDATE__ = true;
//Volt.__SIM_NETWORK_STATUS__ = 'NG'; // Simulate the situation that a network error occurrs
//Volt.__RELEASE_RESOURCE_REQUEST__ = false; // Release resource request after the request is completed
//Volt.__SIM_21_9__ = true;   // Simulate the 21:9 resolution
Volt.__USE_2016_UPDATE__ = true;
////////////////////////////////////////////////////////////////////////////////
//// GLOBALS
////////////////////////////////////////////////////////////////////////////////
/**
 * Include modules
 */
//$SAF.require
Volt.requireNoContext('$SAF/safCommon/Volt-global.js');
//// This should be required first.
Volt.require('distribution.min.js');
//// Remove the path '$VOLT_ROOT/modules/' in require to fix bug of require twice.
// ALERT: This should NOT be commented.
//Volt.require('$VOLT_ROOT/modules/modules_distribution.min.js');
Volt.require('$SAF/safui_distribution.min.js');

HALOUtil.applyOrientation();
Volt.require('lib/volt-multi-resolution.js');
Volt.require('lib/volt-common.js');
Volt.require('lib/volt-nav.js');
Volt.require('lib/volt-log.js');

Volt.require('app/router.js');
Volt.KpiMapper = Volt.require('app/common/kpiMapper.js');
Volt.DeviceInfoModel = Volt.require('app/models/deviceInfoModel.js');
Volt.i18n = Volt.require('lib/volt-multilingual.js');

var voltapi = Volt.require('$VOLT_ROOT/modules/voltapi_bridge.js'),
    Backbone = Volt.require('lib/volt-backbone.js'),
    KPI = Volt.require('lib/volt-kpi.js'),
    AppInstallMgr = Volt.require('app/common/appInstallMgr.js'),
    //Models = Volt.require('app/models/models.js'),
    DownloadedAppsMgr = Volt.require('app/common/downloadedAppsMgr.js'),
    EventMediator = Volt.require('app/common/eventMediator.js'),
    CommonDefines = Volt.require('app/common/commonDefines.js'),
    ServerAPI = Volt.require('app/common/serverAPI.js'),
    CommonWidgetPopup = Volt.require('app/common/commonWidgetPopup.js'),
    CommonFunctions = Volt.require('app/common/commonFunctions.js'),
    MagicKey = Volt.require('app/common/MagicKey.js'),
    AppController = Volt.require('app/controllers/app-controller.js');

// Indicate if the app is in Quick View Mode
Volt.bQuickView = false; // Whether app is in QuickView Mode
var startView = "myapps"; //smartHubPopupView //'whatsnew';
var hiddenKeyArray = [];
var developKeyArray = [];
var exitKeyArray = [];

Volt.preloadFlag = false;
Volt.launchFlag = true;
Volt.smartHubInfoFlag = false;
Volt.bAutoUpdateShowing = false;
////////////////////////////////////////////////////////////////////////////////
//// PUBLIC FUNCTIONS
////////////////////////////////////////////////////////////////////////////////
/**
 * Entry point for Volt application
 */
var initialize = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(010,"blue", "");
    Volt.log("[app.js] Apps Version: " + Volt.AppsVersion);

    var sAgreedView;
    if (this.loggingEmp) {
        sAgreedView = this.loggingEmp.execute("IsAgreedWith", 'viewing');
    }
    
    if (sAgreedView === 1) {
        try {
            HALOUtil.enableLogging(true);
            Volt.log('[app.js] HALOUtil.enableLogging');
        } catch (ex) {
            Volt.log('[app.js] cannot find HALOUtil.enableLogging');
        }
    }

    function startApp(flagDetail) {
        Volt.log('[app.js @startApp]');

        // Setup Post-Load modules
        //setupEnv('POST');
        ServerAPI.initialize();
		Volt.require('app/models/models.js').initialize();
		if(flagDetail){
        setupEnv('POST');
		}else{
			EventMediator.once('APPS_POST_LOAD', postload, this);
		}

        if (Volt.bQuickView) {
            Volt.bQuickView = false;
            Backbone.history.navigate(startView, {
                trigger: true,
                replace: true,
            });
        }
    }

    setBackgroundBg();
    Stage.show(); // show apps panel, request from Volt UIFW

    // Setup Pre-Load modules
    setupEnv('PRE');

    if (startView === 'whatsnew') {
        Volt.bQuickView = true;
        showQuickView();

        if (Volt.post) {
            Volt.log('[app.js @initialize] Post setEnv via Volt.post()');
            Volt.post(startApp);
        } else {
            Volt.log('[app.js @initialize] Post setEnv via Volt.setTimeout()');
            Volt.setTimeout(startApp, 150);
        }

    } else { // Into detail
        Volt.isDeepLink = true;
        try { startApp(true); } catch (eSA) { Volt.log("[app.js] startApp exception: " + eSA); }
        Volt.log("[app.js] isDeepLink true ");
    }
    //VDUtil.ANNOTATE_CHANNEL_END(010);
};

/**
 * Key event listener from volt engine
 * @param keycode
 * @param type
 */
var onKeyEvent = function (keycode, type) {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(011,"blue", "");
    Volt.log("[app.js @onKeyEvent] keycode : " + Volt.getKeyName(keycode, type));
    if (keycode === Volt.KEY_RETURN && type === Volt.EVENT_KEY_PRESS && Volt.isSearchHiding === true){
        Volt.log("[app.js @onKeyEvent], the return is pressed on searchall view. Do nothing");
        return;
    }
	if( (keycode === Volt.KEY_JOYSTICK_UP) && (Volt.bMoveInCategory === true) ){
		Volt.log("[app.js @onKeyEvent] focus move in category,don't move to search button");
		return;
	}
	if(!Volt.iSWNewRenderReady && !Volt.isDeepLink){
		Volt.log("[app.js @onKeyEvent] iSWNewRenderReady not ready");
		return;
	}
	if(!Volt.isCategoryOk && !Volt.isDeepLink){
		Volt.log("[app.js @onKeyEvent] Category not ready");
		return;
	}
    
	if(Volt.isShowingOption){
		Volt.log("[app.js @onKeyEvent] showing option popup,don't receive key event");
		return;
	}
    if (type === Volt.EVENT_KEY_PRESS) {
        MagicKey.onKeyPress(keycode);

        Volt.Debugger.onKeyEvent(keycode);

        if (keycode === Volt.KEY_EXIT) {
            if (AppController.ifSupportExitKey()) {
                AppController.exit();
            } else {
                Volt.setTimeout(function () {
                    Volt.quit();
                }, 1);
            }
            return;
        }
    }
    if (true === checkSmartHubKey(keycode, type)) {
        CommonWidgetPopup.showMessage(CommonDefines.MsgBoxType.MSGBOX_TYPE_SMARTHUB_INFO);
        return;
    }
    if (true === checkdevelopKey(keycode, type)) {
        Volt.log("[app.js] onKeyEvent show develop popupp ");
        var param = {};
        Backbone.history.navigate('commonpopup/' + JSON.stringify(param), {
            trigger: true
        });
        return;
    }
    if (true === checkExitKey(keycode, type)) {
        Volt.setTimeout(function () {
            Volt.exitKey();
        },1);
        return;
    }
    var loadingPopup = Volt.require("lib/views/loading-popup.js");

    //when loading popup is show,only reactive to KEY_RETURN/EVENT_KEY_PRESS
    if (false && true === loadingPopup.createFlag) {
        if (keycode === Volt.KEY_RETURN && type === Volt.EVENT_KEY_PRESS) {
            Volt.log("[app.js] loadingPopup:" + JSON.stringify(loadingPopup.options));
            if (loadingPopup.options && loadingPopup.options.bLaunching) {
                EventMediator.trigger('COMMON_POPUP_KEY_RETURN_RELEASE');
                return;
            } else {
                EventMediator.trigger('EVENT_OVERLAY_HIDE_LOADING');
            }

        } else {
            Volt.log("[app.js] loadingPopup return");
            return;
        }
    }

    // if Volt.Nav didn't process the event, the app will process it.
    if (Volt.Nav.onKeyEvent(keycode, type) === false) {
        if (keycode === Volt.KEY_RETURN && type === Volt.EVENT_KEY_PRESS) {
            if (Backbone.history.getCount() > 1) {
                if (Backbone.history.getCount() >= 2) {
                    var beforeViewInfo = Backbone.history.location.history[Backbone.history.getCount() - 2];
                    var strBefore = beforeViewInfo.split('/')[0];
                    if (strBefore === "#detail") {
                        if (Volt.DeviceInfoModel.get('networksStatus') !== 'OK') {
                            CommonWidgetPopup.showMessage(CommonDefines.MsgBoxType.TYPE_NETWORK);
                            return;
                        }
                    }
                }
                Backbone.history.back();
            } else if (Backbone.history.getCache('viewName') !== 'main') {
                Volt.log('[app.js @onKeyEvent] Quit');
                Volt.setTimeout(function () {
                    Volt.quit();
                }, 1);
            } else {
                Volt.log('[app.js] exit apps panel, apps panel will hide in background');
				//scene.hide(); // for performance
                Volt.exit();
            }
        }
    }
    //VDUtil.ANNOTATE_CHANNEL_END(011);
};
Volt.onKeyEvent = onKeyEvent;

////////////////////////////////////////////////////////////////////////////////
//// PRIVATE FUNCTIONS
////////////////////////////////////////////////////////////////////////////////
// phase: 'PRE', 'POST'
function setupEnv(phase) {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(012,"blue", "");
    if (phase === 'PRE') {
        Volt.log("[app.js] @setupEnv PRE");

        if (Volt.browser) {
            Volt.DeviceInfoModel.set('networksStatus', 'OK');
        }
        Volt.APPS_REVERSE = (HALOUtil.getOrientation() === 'right-to-left');
        Volt.log("[app.js] scene.width = " + scene.width + " Volt.APPS_REVERSE = " + Volt.APPS_REVERSE);

        var lang = Volt.DeviceInfoModel.getMenuLang();
        Volt.i18n.init({
            lng: lang,
            resGetPath: 'lang/<<lng>>.json',
            getAsync: false,
            interpolationPrefix: '<<',
            interpolationSuffix: '>>'
        }, function (t) {});

        // Note: All templates should be required after i18n initialized.
        Volt.require('app/views/overlay-view.js');
        //initWASEmp();
        initNetworkEmp();
        checkReset(); //use this api need the image after 2014 11.11

        //fix DF160428-00518, need to create common resource earlier by lihao.zha@20160428
        CommonFunctions.createCommonlResource();
        // This only should be called once.
        // Fix: DF150107-01112: [Apps] Encountered fatal error happen when enter to Skype install page
        Backbone.history.start();

    } else if (phase === 'POST') {
        Volt.log("[app.js] @setupEnv POST");

        // Tasks must be initialized before initWAS
       // ServerAPI.initialize();
        DownloadedAppsMgr.initialize();
        
        // Async Tasks, which need time to init at background
        initWASEmp();
        //initNetworkEmp();
        initContentsMgrEmp();
        
        // Tasks non-related with timing. init at last
        AppInstallMgr.initialize();
        //checkAccessibility(); //Volt Panel Accessibility (High Contrast & Enlarge)
        
        // Initialize Models
       // Volt.require('app/models/models.js').initialize();
    }
    checkCountryCode();
    //VDUtil.ANNOTATE_CHANNEL_END(012);
}

function checkCountryCode(isReset){
    Volt.log("[App.js]@checkCountryCode");
    //1.compare last and current country code, same: nothing; different: clear cache data 
    var localStorage = Volt.require("lib/volt-local-storage.js");
    var lastCountry = localStorage.getItem('countryCode');
    
    var currentCountry = Vconf.getString(CommonDefines.Vconf.DB_COMSS_COUNTRYCODE);
    Volt.log("[App.js]@checkCountryCode, lastCountry = " + lastCountry + ", currentCountry = " + currentCountry);
    
    if(lastCountry !== currentCountry){
        Volt.log("[App.js]@checkCountryCode, country code is diff. clear cache data");
        localStorage.clear();
        localStorage.setItem('countryCode',  currentCountry);
    }
    //listen countrycode  change signal, if changed: clear cache data /store current countrycode into cache
    //EventMediator.on(CommonDefines.Event.CHANGE_COUNTRY_CODE, onCountryCodeChange, this);
}
function onCountryCodeChange(){
    Volt.log("[App.js]@onCountryCodeChange, clear cache." );
    var localStorage = Volt.require("lib/volt-local-storage.js");
    localStorage.clear();
    localStorage.setItem('countryCode', Volt.DeviceInfoModel.get('countryCode'));
   
}
function postload() {
	setupEnv('POST');
}

////////////////////////////////////////////////////////////////////////////////
function onLoad() {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(013,"blue", "");
    Volt.log("[app.js] onLoad");
    Volt.log("[AutoTestLog] Apps launching started"); // Run Apps Start
    //VDUtil.ANNOTATE_CHANNEL_END(013);
}

// From outside
var onShow = function (data) {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(014,"blue", "");
    Volt.log("[app.js] onShow");
	scene.show();

	Volt.isDeactive = false;
	Volt.isShowingOption = false;
	Volt.setDownloadFocus = false;
	Volt.bMoveInCategory = false;
	Volt.bAutoUpdateChecked = false;

    for (var i in data) {
        Volt.log('******************************************SHOW data[' + i + ']:' + data[i]);
        switch (i) {
	        case 'Sub_Menu':
	            var viewName = data[i];
	            if (viewName === 'Event') {
	                startView = 'events';
	            } else if (viewName === 'smartHubInfo') {
	                Volt.smartHubInfoFlag = true;
	                startView = 'whatsnew/smartHubPopupView';
	            } else {
	                startView = 'detail/';
	            }
	            break;
	        case 'widget_id':
	            startView += data[i];
				Volt.deepLinkWidgetId = data[i];

                if(data && data['caller_id']) {
                    startView += '/' + data['caller_id'];
                } else if(data && data['caller']) {
                    startView += '/' + data['caller'];
                }
	            break;
	        default:
	        	break;
        }
    }
    Volt.log('******************************************startView ' + startView);
    //VDUtil.ANNOTATE_CHANNEL_END(014);
};

var onReset = function (data) {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(015,"blue", "");
    Volt.log("[app.js] onReset, data = " + JSON.stringify(data));
    AppController.reset(data);
    //VDUtil.ANNOTATE_CHANNEL_END(015);
};

var onActivate = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(016,"blue", "");
    Volt.log("[app.js] onActivate Volt.preloadFlag = " + Volt.preloadFlag);
    Volt.log("[AutoTestLog] Apps resume started"); // Resume Apps Start

	if(Volt.isShowSearch){
		Volt.log("[app.js] Search is showing,return onActivate!");
		return;
	}
	
    scene.show();
    HALOUtil.enableAUI(true);
	Volt.isDeactive = false;

    voltapi.vconf.setValue(CommonDefines.Vconf.DB_VOLT_LAST_SOURCE, "org.volt.apps");
    voltapi.vconf.setValue(CommonDefines.Vconf.DB_BOOT_LAST_SERVICE, "app-source");

	EventMediator.trigger('EVENT_UPDATE_ADD_HOME_BUTTON');

    if(Volt.preloadFlag) {
        Volt.log("[app.js] onActivate, preload status, send event to set focus to gridlist");

        Volt.preloadFlag = false;
        Volt.log("[app.js] onActivate, preload status, Volt.smartHubInfoFlag = " + Volt.smartHubInfoFlag + ", Volt.bAutoUpdateShowing = " + Volt.bAutoUpdateShowing);
        if(Volt.smartHubInfoFlag == false && Volt.bAutoUpdateShowing == false){
            EventMediator.trigger(CommonDefines.Event.EVENT_PRELOAD_SET_FOCUS);
        }
    }

    //For AD
    if(Vconf.getInteger(CommonDefines.Vconf.DB_ADAGENT_CONFIG_APPSAD) === 1){
        if(Volt.launchFlag) {
            EventMediator.trigger('REQUEST_AD'); 
        } else{
            EventMediator.trigger('IMPRESSION_AD');  
        }
    }
    CommonFunctions.disableMenu();

    //DF150430-00412 change turn off 3D mode location by lihao.zha@20150526
    var dMode = VDUtil.get3dMode(); // <- getting 3d status
    Volt.log("[app.js] onActivate dMode ="+ dMode);
    if (dMode !== 0) {
        VDUtil.set3dMode(0); //3D effect off <- setting 3d off
    }

    // @xiaojun.wang|20150121: Fix CH150120-02178. When showing panel, send 'APPSTART'
    if (Volt.DeviceInfoModel.isWASReady()) {
        voltapi.Logging.sendVoltLog("APPRESUME", false);
    } else {
        EventMediator.once(CommonDefines.Event.WAS_READY, function () {
            voltapi.Logging.sendVoltLog("APPRESUME", false);
        });
    }
    
    AppController.activate();

    //hide search button's tooltip when enter detail view from search all view
    EventMediator.trigger('EVENT_HIDE_HEADER_TOOLTIP');
    
    CommonFunctions.setAppState(CommonDefines.AppState.APP_STATE_ACTIVATE);
    if (!Volt.bQuickView) {
        if (Volt.DeviceInfoModel.get('mls') === 1) {
            EventMediator.trigger('VOLT_ACTIVATE');
        } else {
            Volt.setTimeout(function () {
                EventMediator.trigger('VOLT_ACTIVATE');
            }, 1);
        }
    }

    VDUtil.activateScreenSaver(); //set default value : ("DEFAULT", 0, 0, 2, 2)
    //VDUtil.ANNOTATE_CHANNEL_END(016);
};

var onDeactivate = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(017,"blue", "");
    Volt.log("[app.js] onDeactivate");

	if(Volt.isShowSearch){
		Volt.log("[app.js] Search is showing,return onDeactivate!");
		return;
	}
	
	Volt.isDeactive = true;
	Volt.isShowingOption = false;
    Volt.appsExist = true;
    Volt.deepLinkWidgetId = null;
    EventMediator.trigger('EVENT_HIDE_TOOLTIP');
	EventMediator.trigger(CommonDefines.Event.CLOSE_RATING_POPUP);

    //For AD
    if(Vconf.getInteger(CommonDefines.Vconf.DB_ADAGENT_CONFIG_APPSAD) === 1){
        EventMediator.trigger('CLOSE_AD');
        EventMediator.trigger('REQUEST_AD');
    }
    
    AppController.deactivate();
    
    if (Volt.DeviceInfoModel.get('mls') === 1) {
        EventMediator.trigger('VOLT_DEACTIVATE');
    } else {
        Volt.setTimeout(function () {
            if (CommonFunctions.getAppState() !== CommonDefines.AppState.APP_STATE_EXIT) {
                CommonFunctions.setAppState(CommonDefines.AppState.APP_STATE_DEACTIVATE);
            }
            
            EventMediator.trigger('VOLT_DEACTIVATE');
        }, 1);
/*        
        if (typeof gc === 'function') {
            Volt.setTimeout(function () {
                Volt.log('[app.js @onDeactivate] gc()');
                gc();
            }, 800);
        }
*/
    }
    //VDUtil.ANNOTATE_CHANNEL_END(017);
};

var onResume = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(018,"blue", "");
    Volt.log("[app.js] onResume");
	Volt.isDeactive = false;
	
    EventMediator.trigger('VOLT_RESUME');
	if(Volt.setDownloadFocus){
		EventMediator.trigger('EVENT_DETAIL_SET_BUTTON_FOCUS');
		Volt.setDownloadFocus = false;
	}
    CommonFunctions.disableMenu();
    if(Volt.KpiMapper.getPrevPage()){
        Volt.log("[app.js] send enterPage log");
        Volt.KpiMapper.enterPage(Volt.KpiMapper.getPrevPage().eventName);
    }
    
    // @xiaojun.wang|20150121: Fix CH150120-02178. When showing panel, send 'APPSTART'
    if (Volt.DeviceInfoModel.isWASReady()) {
        voltapi.Logging.sendVoltLog("APPRESUME", true);
    } else {
        EventMediator.once(CommonDefines.Event.WAS_READY, function () {
            voltapi.Logging.sendVoltLog("APPRESUME", true);
        });
    }
    //VDUtil.ANNOTATE_CHANNEL_END(018);
};

var onPause = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(019,"blue", "");
    Volt.log("[app.js] onPause");
	Volt.isDeactive = true;
    Volt.appsExist = true;
    Volt.deepLinkWidgetId = null;
    CommonFunctions.enableMenu();
    if(Volt.KpiMapper.getCurrentPage()){
        Volt.log("[app.js] send leavePage log");
        Volt.KpiMapper.leavePage(Volt.KpiMapper.getCurrentPage().eventName);
    }
    EventMediator.trigger('VOLT_PAUSE');
    
    //// @xiaojun.wang|20150121: Fix CH150120-02178. When hiding panel, send 'APPSTOP'
    if (Volt.DeviceInfoModel.isWASReady()) {
        voltapi.Logging.sendVoltLog("APPPAUSE");
    } else {
        EventMediator.once(CommonDefines.Event.WAS_READY, function () {
            voltapi.Logging.sendVoltLog("APPPAUSE");
        });
    }
    //VDUtil.deactivateScreenSaver();
    //VDUtil.ANNOTATE_CHANNEL_END(019);
};

var onHide = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(020,"blue", "");
    Volt.log("[app.js] onHide");
    CommonFunctions.enableMenu();
    EventMediator.trigger('VOLT_HIDE');
    Volt.KpiMapper.endKPI();

    //// @xiaojun.wang|20150121: Fix CH150120-02178. When hiding panel, send 'APPSTOP'
    if (Volt.DeviceInfoModel.isWASReady()) {
        voltapi.Logging.sendVoltLog("APPPAUSE");
    } else {
        EventMediator.once(CommonDefines.Event.WAS_READY, function () {
            voltapi.Logging.sendVoltLog("APPPAUSE");
        });
    }
    //VDUtil.ANNOTATE_CHANNEL_END(020);
};

var onUnload = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(021,"blue", "");
    Volt.log("[app.js] onUnload");
    if(Volt.KpiMapper.getCurrentPage()){
        Volt.log("[app.js] send leavePage log");
        Volt.KpiMapper.leavePage(Volt.KpiMapper.getCurrentPage().eventName);
    }
    EventMediator.trigger('VOLT_UNLOAD');
    //VDUtil.ANNOTATE_CHANNEL_END(021);
};

Volt.addEventListener(Volt.ON_LOAD, onLoad);
if (typeof Volt.ON_PRELOAD !== "undefined") {
    Volt.addEventListener(Volt.ON_PRELOAD, function(args){
        Volt.log("[app.js] onPreload Volt.preloadFlag : " +  Volt.preloadFlag);
        HALOUtil.enableAUI(false);
        Volt.preloadFlag = true;
        onShow();
        initialize();
    });
}
Volt.addEventListener(Volt.ON_SHOW, onShow);
Volt.addEventListener(Volt.ON_DEACTIVATE, onDeactivate);
Volt.addEventListener(Volt.ON_PAUSE, onPause);
Volt.addEventListener(Volt.ON_RESUME, onResume);
Volt.addEventListener(Volt.ON_ACTIVATE, onActivate);
Volt.addEventListener(Volt.ON_HIDE, onHide);
Volt.addEventListener(Volt.ON_UNLOAD, onUnload);
Volt.addEventListener(Volt.ON_RESET, onReset);

function showQuickView() {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(022,"blue", "");
    Backbone.history.navigate('main', {
        trigger: true
    });
    //VDUtil.ANNOTATE_CHANNEL_END(022);
}

var setBackgroundBg = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(023,"blue", "");
    Volt.log("[app.js]setBackgroundBg, high contrast = " + Volt.DeviceInfoModel.get('highContrast'))
    if(Volt.DeviceInfoModel.get('highContrast')) {
        scene.color = Volt.hexToRgb('#000000');
        HALOUtil.highContrast = true;
        edenFocusManager.setFocusImage({src:"file:///usr/share/COMMONRESOURCE/IMAGE/COMMON/HIGHLIGHT_BLACK/stroke/highlight_stroke_a.png", margin: {top: 0, bottom: 0, left: 0, right: 0} });
    } else {
        scene.color = Volt.hexToRgb('#475867');
        HALOUtil.highContrast = false;
        edenFocusManager.setFocusImage({src:"$SAF/safUIElement/safImg/1080p/highlight/highlight_stroke.png", margin: {top: 0, bottom: 0, left: 0, right: 0} });
    }
    //VDUtil.ANNOTATE_CHANNEL_END(023);
};

var checkSmartHubKey = function (keycode, type) {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(024,"blue", "");
    var ret = false;
    var arrayPopNum = 0;
    if (type === Volt.EVENT_KEY_RELEASE) {
        return;
    }
    //Volt.log("[app.js] checkSmartHubKey - keycode : " + keycode);
    switch (hiddenKeyArray.length) {
    case 0:
        if (Volt.KEY_CHUP === keycode || Volt.KEY_FF === keycode) {
            Volt.log("[app.js] checkSmartHubKey -Hidden Key is ok1");
            hiddenKeyArray[0] = keycode;
        }
        break;
    case 1:
        if (Volt.KEY_CHUP === keycode || Volt.KEY_2 === keycode) {
            Volt.log("[app.js] checkSmartHubKey -Hidden Key is ok2");
            hiddenKeyArray[1] = keycode;
        } else {
            arrayPopNum = 1;
        }
        break;
    case 2:
        if (Volt.KEY_CHDOWN === keycode || Volt.KEY_8 === keycode) {
            Volt.log("[app.js] checkSmartHubKey -Hidden Key is ok3");
            hiddenKeyArray[2] = keycode;
        } else {
            arrayPopNum = 2;
        }
        break;
    case 3:
        if (Volt.KEY_CHUP === keycode || Volt.KEY_9 === keycode) {
            Volt.log("[app.js] checkSmartHubKey -Hidden Key is ok4");
            hiddenKeyArray[3] = keycode;
        } else {
            arrayPopNum = 3;
        }
        break;
    case 4:
        if (Volt.KEY_PLAY_BACK === keycode || Volt.KEY_1 === keycode) {
            Volt.log("[app.js] checkSmartHubKey -Hidden Key is ok5");
            ret = true;
        }
        arrayPopNum = 4;
        break;
    default:
        break;
    }
    for (var i = 0; i < arrayPopNum; i++) {
        hiddenKeyArray.pop();
    }
    //Volt.log("[app.js] checkSmartHubKey -hiddenKeyArray.length is " + hiddenKeyArray.length);
    //VDUtil.ANNOTATE_CHANNEL_END(024);
    return ret;
};
var checkdevelopKey = function (keycode, type) {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(025,"blue", "");
    var ret = false;
    var arrayPopNum = 0;
    if (type === Volt.EVENT_KEY_RELEASE) {
        return;
    }
    //Volt.log("[app.js] checkdevelopKey - keycode : " + keycode);
    switch (developKeyArray.length) {
    case 0:
        if (Volt.KEY_1 === keycode) {
            developKeyArray[0] = keycode;
        }
        break;
    case 1:
        if (Volt.KEY_2 === keycode) {
            developKeyArray[1] = keycode;
        } else {
            arrayPopNum = 1;
        }
        break;
    case 2:
        if (Volt.KEY_3 === keycode) {
            developKeyArray[2] = keycode;
        } else {
            developKeyArray = 2;
        }
        break;
    case 3:
        if (Volt.KEY_4 === keycode) {
            developKeyArray[3] = keycode;
        } else {
            arrayPopNum = 3;
        }
        break;
    case 4:
        if (Volt.KEY_5 === keycode) {
            Volt.log("[app.js] checkdevelopKey -Hidden Key is ok");
            ret = true;
        }
        arrayPopNum = 4;
        break;
    default:
        break;
    }
    for (var i = 0; i < arrayPopNum; i++) {
        developKeyArray.pop();
    }
    //VDUtil.ANNOTATE_CHANNEL_END(025);
    //Volt.log("[app.js] checkdevelopKey -developKeyArray.length is " + developKeyArray.length);
    return ret;
};
var checkExitKey = function (keycode, type) {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(026,"blue", "");
    var ret = false;
    var arrayPopNum = 0;
    if (type === Volt.EVENT_KEY_RELEASE) {
        return;
    }

    switch (exitKeyArray.length) {
    case 0:
        if (Volt.KEY_MUTE === keycode || Volt.KEY_FF === keycode) {
            exitKeyArray[0] = keycode;
        }
        break;
    case 1:
        if (Volt.KEY_4 === keycode) {
            exitKeyArray[1] = keycode;
        } else {
            arrayPopNum = 1;
        }
        break;
    case 2:
        if (Volt.KEY_4 === keycode) {
            exitKeyArray[2] = keycode;
        } else {
            arrayPopNum = 2;
        }
        break;
    case 3:
        if (Volt.KEY_4 === keycode) {
            exitKeyArray[3] = keycode;
        } else {
            arrayPopNum = 3;
        }
        break;
    case 4:
        if (Volt.KEY_4 === keycode) {
            Volt.log("[app.js] checkExit -Hidden Key is ok");
            ret = true;
        }
        arrayPopNum = 4;
        break;
    default:
        break;
    }
    for (var i = 0; i < arrayPopNum; i++) {
        exitKeyArray.pop();
    }
    //VDUtil.ANNOTATE_CHANNEL_END(026);
    return ret;
};
var checkReset = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(027,"blue", "");
    Volt.log("[app.js] checkReset()");
    //use this api need the image after 2014 11.11
    if (SmartHubReset && SmartHubReset.needReset) {
        if (SmartHubReset.needReset()) {

            var localStorage = Volt.require("lib/volt-local-storage.js");
            localStorage.clear();
            SmartHubReset.resetComplete();
        } else {
            Volt.log("[app.js] not need reset");
        }
    }
    //VDUtil.ANNOTATE_CHANNEL_END(027);
};
var checkAccessibility = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(028,"blue", "");
    var highContrast = Volt.DeviceInfoModel.get('highContrast');
    Volt.log("[app.js] checkAccessibility:highContrast is " + highContrast);
    if (highContrast) {
        HALOUtil.highContrast = true;
    } else {
        HALOUtil.highContrast = false;
    }

    var focusZoom = Volt.DeviceInfoModel.get('focusZoom');
    Volt.log("[app.js] checkAccessibility:focusZoom is " + focusZoom);
    if (focusZoom) {
        HALOUtil.enlarge = true;
    } else {
        HALOUtil.enlarge = false;
    }
    //VDUtil.ANNOTATE_CHANNEL_END(028);
};

var addNetworkListener = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(029,"blue", "");
    voltapi.network.networkConnectionListener(
        function (type) {
            Volt.log("[app.js] network onconnect, type is " + type); // type 0:cable, 1: wireless, 2: gateway
//            EventMediator.trigger(CommonDefines.Event.CONNECT_NETWORK);
            EventMediator.trigger('EVENT_NETWORK_CONNECTION','OK');
        },
        function (type) {
            Volt.log("[app.js] network ondisconnect, type is " + type);
//            EventMediator.trigger(CommonDefines.Event.DISCONNECT_NETWORK);
            EventMediator.trigger('EVENT_NETWORK_CONNECTION','NG');
        }
    );
    Volt.log('[app.js] networksStatus: ' + Volt.DeviceInfoModel.get('networksStatus'));
    //VDUtil.ANNOTATE_CHANNEL_END(029);
};

var initNetworkEmp = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(030,"blue", "");
    Volt.log("[app.js] initNetworkEmp()");
    var networkBridge = requireLibrary("voltnetworkbridge");
    var ret = voltapi.network.init(networkBridge);
    Volt.log("[app.js] initNetworkEmp() ret = " + ret);
    if(Vconf.getInteger(CommonDefines.Vconf.DB_SDK_EMULATOR) === 1){ // For SDK
        Volt.DeviceInfoModel.set('networksStatus', 'NG');
    } else if(ret) {
        if (false === voltapi.network.checkNetworkStatus()) {
            Volt.log('network is disconnected');
            Volt.DeviceInfoModel.set('networksStatus', 'NG');
        } else {
            Volt.log('network is connected');
            Volt.DeviceInfoModel.set('networksStatus', 'OK');
        }
        this.addNetworkListener();
    }
    
    /*var retry = 0;
    var self = this;

    function networkAsyncCallback(is_success) {
        Volt.log('networkAsyncCallback Successful or not:::' + is_success);

        if(Vconf.getInteger(CommonDefines.Vconf.DB_SDK_EMULATOR) === 1){ // For SDK
            Volt.DeviceInfoModel.set('networksStatus', 'NG');
        } else {
            if (Volt.__SIM_NETWORK_STATUS__) {
                Volt.DeviceInfoModel.set('networksStatus', Volt.__SIM_NETWORK_STATUS__);
            } else {
                if (false === voltapi.network.checkNetworkStatus()) {
                    Volt.log('network is disconnected');
                    Volt.DeviceInfoModel.set('networksStatus', 'NG');
                } else {
                    Volt.log('network is connected');
                    Volt.DeviceInfoModel.set('networksStatus', 'OK');
                }
            }

            if (is_success) {
                self.addNetworkListener();
            } else {
                Volt.log('networkAsyncCallback Fail, retry::' + retry);
                if (retry < 1) {
                    voltapi.network.initAsync(networkAsyncCallback);
                    retry++;
                }
            }
        }
    }
    voltapi.network.initAsync(networkAsyncCallback);
    //VDUtil.ANNOTATE_CHANNEL_END(030);*/
};

var initContentsMgrEmp = function () {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(031,"blue", "");
    Volt.log("[app.js] initContentsMgrEmp()");
    var retry = 0;
    var onOpenCallback = function (is_success) {
        Volt.log('contentMgrAsynCallback:::::is_success=>' + is_success);
        if (is_success) {
            Volt.log("[app.js] Success Callback of ContentsMgr.initAsync()");
            var bConnect = voltapi.ContentsMgr.connect();
            Volt.log("[app.js] checkUSB(), connect: " + bConnect);
        } else {
            Volt.log("[app.js] Fail Callback of ContentsMgr.initAsync(), retry::" + retry);
            if (retry < 1) {
                voltapi.ContentsMgr.initAsync(onOpenCallback, onSuccessCallback, onFailCallback);
                retry++;
            }
        }
    };

    var onSuccessCallback = function (data) {
        Volt.log("[app.js] checkUSB(), connected USB");
        EventMediator.trigger(CommonDefines.Event.CONNECT_USB,data);
    };

    var onFailCallback = function (data) {
        Volt.log("[app.js] checkUSB(), disconnected USB");
        EventMediator.trigger(CommonDefines.Event.DISCONNECT_USB,data);
    };

    voltapi.ContentsMgr.initAsync(onOpenCallback, onSuccessCallback, onFailCallback);
    //VDUtil.ANNOTATE_CHANNEL_END(031);
};

function initWASEmp() {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(032,"blue", "");
    Volt.log('[app.js] initWASEmp()');
    if (voltapi.WAS.isOpened() === false) {
        var ret = voltapi.WAS.init();
        Volt.log('[app.js] initWASEmp() ret = ' + ret);
    }
    EventMediator.trigger(CommonDefines.Event.WAS_READY);
    Volt.KpiMapper.init();
    checkAccessibility();

    // Entry to Views
    if (startView !== 'whatsnew') {
        Backbone.history.navigate(startView, {
            trigger: true
        });
    }
    
    /*var retry = 0;

    function WASAsyncCallback(is_success) {
        Volt.log('WASAsyncCallback Successful or not:::' + is_success);
        if (is_success) {
            Volt.log("[app.js] Callback of WAS.initAsync()");
            EventMediator.trigger(CommonDefines.Event.WAS_READY);
            Volt.KpiMapper.init();
            checkAccessibility();

            // Entry to Views
            if (startView !== 'whatsnew') {
                Backbone.history.navigate(startView, {
                    trigger: true
                });
            }

        } else {
            Volt.log('WASAsyncCallback Fail, retry :::' + retry);
            if (retry < 1) {
                if (voltapi.WAS.isOpened() === false) {
                    voltapi.WAS.initAsync(WASAsyncCallback, WASAsyncReopenCallback);
                    retry++;
                }
            }
        }
    }

    function WASAsyncReopenCallback() {
        Volt.log('WASAsyncReopenCallback Successful');
        EventMediator.trigger(CommonDefine.Event.WAS_READY);
    }

    if (voltapi.WAS.isOpened()) {
        WASAsyncCallback(true);
    } else {
        voltapi.WAS.initAsync(WASAsyncCallback, WASAsyncReopenCallback);
    }
    //VDUtil.ANNOTATE_CHANNEL_END(032);*/
}

function checkDeepLink(data) {
    //VDUtil.ANNOTATE_CHANNEL_COLOR(033,"blue", "");
    var subMenu, route;

    subMenu = data.Sub_Menu;

    if (subMenu === 'detail') {
        if (data.widget_id) {
            Volt.log('Deep Link: true');
            route = 'detail/' + data.widget_id + '/' + data.caller_id;
        } else {
            Volt.log('[app.js @checkDeepLink] Wrong launch parameters');
        }
    }

    // if (data.caller_id && data.caller_id === 'org.tizen.search-all') {
    // Volt.log("[app.js] onReset, caller_id: " + data.caller_id);
    // route += '/' + data.caller_id;
    // } else {
    // Volt.log("[app.js] onReset, caller_id is not exist.");
    // }

    //Volt.log('Deep Link: ' + Volt.__bDeepLink__);
    //VDUtil.ANNOTATE_CHANNEL_END(033);
    return route;
}

var prevKey;
Volt.Debugger = {
    onKeyEvent: function (keyCode) {
        if (!Volt.__DEBUG__) {
            return;
        }

        if (keyCode === Volt.KEY_9) {    // 9 -- Exit
            Volt.setTimeout(function () {
                Volt.quit();
            }, 1);
        }
        
//        if (keyCode === Volt.KEY_8) {
//            Volt.log('[app.js @onKeyEvent] gc()');
//            gc();
//        } else if (keyCode === Volt.KEY_5) {
//            Volt.log('[app.js @onKeyEvent] VDUtil.heapSnapshot()');
//            gc();
//            VDUtil.heapSnapshot();
//        }
//
//        if (Volt.__SIM_21_9__) {
//            if (keyCode === Volt.KEY_4) {
//                Volt.setOffset('-');
//            } else if (keycode === Volt.KEY_6) {
//                Volt.setOffset('+');
//            }
//        }

        // 33 -- Connect, 36 -- Disconnect
        if (Volt.__SIM_NETWORK_STATUS__) {
            if (prevKey === Volt.KEY_3) {
                if (keyCode === Volt.KEY_3) {
                    Volt.__SIM_NETWORK_STATUS__ = 'OK';
                    EventMediator.trigger('EVENT_NETWORK_CONNECTION');
                    keyCode = null;
                } else if (keyCode === Volt.KEY_6) {
                    Volt.__SIM_NETWORK_STATUS__ = 'NG';
                    EventMediator.trigger('EVENT_NETWORK_CONNECTION');
                    keyCode = null;
                }
            }
        }
        prevKey = keyCode;
    }
};
