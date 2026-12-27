var Config = Volt.require("commons/Configs.js").Config;
var ex = Volt.require(Config.SERVER + "commons/ex.js").ex;
var Data = Volt.require(Config.SERVER + "models/Data.js");
var messagePopup = Volt.require(Config.SERVER + "views/MessageView.js").messagePopup;
var toastMessage = Volt.require(Config.SERVER + "views/MessageView.js").toastMsg;
var appList = Data.appList;
var AppData = Data.AppData;
var netFlixCopyBk = Data.netFlixCopyBk;
var AntennaChannelDataList = Data.AntennaChannelDataList;
var AcceleratorData = Data.AcceleratorData;
var Util = Volt.require(Config.SERVER + "commons/Util.js");
var colorUtil = Util.Util;
var countryMgr = Util.countryMgr;
var SIDMgr = Util.SIDMgr;
var panelSupportMgr = Util.panelSupportMgr;

var Source = Volt.require(Config.SERVER + "models/Source.js");
var sourceMan = Source.sourceMan;

var voltapi = Volt.require("modules/voltapi_fs.js");

exports.serverAppData = (function() { // apps accelerator list
	var serverAppData = {
			APPS : [],
			GAMES : [],
			BROWSER : []
	}
	var path = Volt.getAbsolutePath("$APP_DATA/serverAppData.txt");
	var req = new ResourceRequest(path);
	var add_index;
	
	return {
		removeServerAppData : function(contentId, targetAppData) {
			if(contentId == "org.volt.apps") {
				contentId = "APPS";
			} else if(contentId == "org.volt.games") {
				contentId = "GAMES";
			}
			var appArray = serverAppData[contentId];
			var targetAppId = targetAppData.appId;
			Log.e("[EDEN][serverAppData][removeServerAppData] 1) contentId : "+contentId+" / targetAppId : "+targetAppId+" / appArray : "+appArray);
			if(appArray && appArray.length > 0) {
				var arrayLength = appArray.length;
				Log.e("[EDEN][serverAppData][removeServerAppData] 2) arrayLength : "+arrayLength);
				for(var i = 0; i < arrayLength; i++) {
					Log.d("[EDEN][serverAppData][removeServerAppData] 2-"+i+") appArray["+i+"].appId : "+appArray[i].appId+" ==? targetAppId : "+targetAppId+"/ length : "+appArray.length);
					if(appArray[i].appId == targetAppId) {
						appArray.splice(i, 1);
						Log.e("[EDEN][serverAppData][removeServerAppData] 3) Find !!!!!! Splice !!!!!!!!!! after  : "+appArray.length);
						return true;
					}
				}
			}
			return false;
		},
		getServerAppData : function(contentId) {
			Log.d("[EDEN][serverAppData] getServerAppData["+contentId+"]");
			return serverAppData[contentId];
		},
		setServerAppData : function(contentId, dataArr) {
			Log.d("[EDEN][serverAppData] setServerAppData SET >>> contentId : " + contentId);
			serverAppData[contentId] = dataArr;
			Log.d("[EDEN][serverAppData] setServerAppData SET >>> serverAppData[contentId] : " + serverAppData[contentId]+" / json : "+JSON.stringify(serverAppData[contentId]));
		},
		updateServerOriginalIcon : function(targetAppData, destAppData) {
			if(typeof(targetAppData) == "object" && typeof(destAppData) == "object") {
				if(destAppData.icon) {
					targetAppData.icon = destAppData.icon;
				}
				if(destAppData.launcherNormalIcon) {
					targetAppData.launcherNormalIcon = destAppData.launcherNormalIcon;
				}
				if(destAppData.launcherFocusedIcon) {
					targetAppData.launcherFocusedIcon = destAppData.launcherFocusedIcon;
				}
				if(destAppData.icon) {
					targetAppData.acceleratorNormalIcon = destAppData.acceleratorNormalIcon;
				}
				return targetAppData;
			} else {
				return targetAppData;
			}
		},
		containAccAppData : function(contentId, accAppId) {
			Log.e("[EDEN] [DAO.js] [serverAppData] [containAccAppData] / contentId : "+contentId+" / accAppId : "+accAppId);
			try {
				var appName = "";
				var appId = "";
				
				if(contentId == "org.volt.apps" || contentId == "APPS" || contentId == "web_app") {
					appName = "APPS";
					appId = "org.volt.apps";
				} else if(contentId == "org.volt.apps" || contentId == "GAMES" || contentId == "game_app") {
					appName = "GAMES";
					appId = "org.volt.games";
				}
				
				if(appName != "" && appId != "") {
					var serverAccArr = this.getServerAppData(appName);
					if(typeof(serverAccArr) == "object") {
						var arrSize = serverAccArr.length;
						for(var i = 0; i < arrSize; i++) {
							if(serverAccArr[i].appId == accAppId) {
								Log.e("[EDEN] [DAO.js] [serverAppData] [containAccAppData] ----- return serverAccArr[i]");
								return serverAccArr[i];
							}
						}
					}
				}
				Log.e("[EDEN] [DAO.js] [serverAppData] [containAccAppData] ----- return false");
				return false;
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [serverAppData] containAccAppData / ON_JS_ERROR : "+e);
				return false;
			}
		},
		save : function() {
			req.method = "PUT";
			req.data =  JSON.stringify(serverAppData); 
			req.success = function(data, state, response) {
				Log.d("[EDEN][serverAppData] Save server data - Success!!! // data : "+data);
			};
			req.error = function(response, state, exception) {
				Log.e("[EDEN][serverAppData] Save server data - Error!!! " + exception+" / response : "+response);
				
				Log.e('serverAppData status :'+state);
				Log.e('serverAppData exception :'+exception);
				
				 for(var i in response) {
					 Log.e('serverAppData response['+i+']:'+response[i]);
				 }
			};
			req.process();
		},
		load : function(successCB, errorCB) {
			Log.d("[EDEN][serverAppData] load!!"); 
			req.method = "GET";
			req.async = false;
			req.success = function(data, state, response) {
				Log.d("[EDEN][serverAppData] Load server data - Success!!!");
				if(typeof(successCB) == "function") {
					successCB(data, state, response);
				}
				Log.d("[EDEN] ####### serverAppData load success -> data : "+data+" / typeof(data) "+typeof(data));
				try {
					var parsingData = JSON.parse(data);
					serverAppData['APPS'] = parsingData['APPS'];
					serverAppData['GAMES'] = parsingData['GAMES'];
					serverAppData['BROWSER'] = parsingData['BROWSER'];
				} catch(e) {
					Log.e("[EDEN] ####### serverAppData load ERROR : "+e);
				}
			};
			req.error = function(response, state, exception) {
				Log.e("server data - Error!!! " + exception+" / response : "+response);	
				Log.e('serverAppData status :'+state);
				Log.e('serverAppData exception :'+exception);
				
				for(var i in response) { Log.e('serverAppData response['+i+']:'+response[i]); }
				if(typeof(errorCB) == "function") { errorCB(response, state, exception); }
			};
			req.process();
		},
		revertToRecommendedList: function(contentId, targetApp, cb){
			var appName = null;
			var appId = null;
			var title = "Recommended for You";
			var titleSID = "TV_SID_EDEN_RECOMMENDED_FOR_YOU";
			if(contentId == "org.volt.apps" || contentId == "APPS" || contentId == "web_app") {
				appName = "APPS";
				appId = "org.volt.apps";
				title = "Recommended Apps";
				titleSID = "TV_SID_EDEN_RECOMMENDED_APPS";
			} else if(contentId == "org.volt.games" || contentId == "GAMES" || contentId == "game_app") {
				appName = "GAMES";
				appId = "org.volt.games";
				title = "Recommended Games";
				titleSID = "TV_SID_GAMES_MSG_RECOMMENDED_GAMES";
			} /*else if(contentId == "org.tizen.browser" || contentId == "BROWSER" || contentId == "bookmark") {
				appName = "WEB BROWSER";
				appId = "org.tizen.browser";
				title = "Recommended For You";
				titleSID = "TV_SID_EDEN_RECOMMENDED_FOR_YOU";
			}*/
			
			////////////// add to featured
			// compare server original featured data 
			var targetAppId = targetApp.appId;
			var serverAppDataArrIdx = null;
			var featuredAccIdx = -1;
			Log.d("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] serverAppData["+appName+"]  : "+ serverAppData[appName]);

			for(var i = 0; i < serverAppData[appName].length; i++) {
				Log.d("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] ## targetAppId : "+ targetAppId +" / "+ targetApp.name);
				Log.d("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] ## serverAppDataArr[i].appId : "+ serverAppData[appName][i].appId + " / " + serverAppData[appName][i].title); 
				if(targetAppId == serverAppData[appName][i].appId) {
					serverAppDataArrIdx = i; //index of removed app in recommended list
					break;
				}
			}
			if(serverAppDataArrIdx == null) {
				Log.d("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] serverAppDataArrIdx is null !! return !!");
				return false;
			}
			Log.d("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] serverAppDataArrIdx : "+serverAppDataArrIdx);
			
			var app = appList.getByAppId(appId);
			featuredAccIdx = app.getAcceleratorListIndexByAccId('SERVER');
			Log.d("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] featuredAccIdx : " + featuredAccIdx);
		
			add_index = 0;
			
			Log.e("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] ----BEFORE--targetApp title "+targetApp.title);
			if(targetApp.hasOwnProperty('title')){
				targetApp.title = "";
			}
			Log.e("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] ---AFTER--targetApp title "+targetApp.title);
			
			////////// FOR LOCK
			if(voltapi.WAS.isOpened() == true) {
				var wasAppInfo =  voltapi.WAS.getAppInfo(targetAppId);
				if(wasAppInfo != -3 && wasAppInfo != -1) {
					targetApp.isLock = (wasAppInfo.is_lock == 0) ? false : true;
				} else {
					targetApp.isLock = false;
				}
			}
			////////// FOR LOCK
			
			// get current featured app list
			if(featuredAccIdx == -1) { // not exist
				var newAccDatasArr = [targetApp];
				
				if(app.hasAccelerators()) { // add to
					if(exports.viewingMgr.isExistViewingAccel(app) == true) {
						Log.d("[EDEN][DAO.js][revertToRecommendedList][viewingMgr] exist viewing accelerator ! splice server accelerator 1 !");
						app.accelerators.splice(1, 0, new AcceleratorData(title, newAccDatasArr, { w : 250, h : 250 }, 'SERVER', titleSID));
					} else {
						Log.d("[EDEN][DAO.js][revertToRecommendedList][viewingMgr] not exist viewing accelerator ! unshift server accelerator !");
						app.accelerators.push(new AcceleratorData(title, newAccDatasArr, { w : 250, h : 250 }, 'SERVER', titleSID));
					}
				} else { // nothing
					app.accelerators = [ new AcceleratorData(title, newAccDatasArr, { w : 250, h : 250 }, 'SERVER', titleSID) ];
				}
				var message =  {"updateInfo"  : "ADD" , "type": "SERVER","launcherId" : ""+app.id+"","appId": ""+targetApp.id+"","order":"0", "name" : ""+targetApp.name+""};
				exports.localAppData.save(message);
				Log.e("[EDEN][DAO.js] [Mobile][sendUpdateEventToMobile] ADD TO ACCEL!!!!!!!!"+JSON.stringify(message));
			} else { // exist
				Log.d("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] exist recommedened !");
				for(var j in app.accelerators[featuredAccIdx].appDatas) {
					for(var k = 0; k < serverAppDataArrIdx; k++){
						if(app.accelerators[featuredAccIdx].appDatas[j].appId == serverAppData[appName][k].appId) {
							Log.d("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] # app.accelerators[featuredAccIdx].appDatas[j].appId : "+app.accelerators[featuredAccIdx].appDatas[j].appId+" / serverAppDataArr[k].appId : "+serverAppData[appName][k].appId);
							add_index ++;
						}
					}
				}
				Log.d("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] add add_index :"+add_index);
				app.accelerators[featuredAccIdx].add(add_index, targetApp);
				var message =  {"updateInfo"  : "ADD" , "type": "SERVER","launcherId" : ""+app.id+"","appId": ""+targetApp.id+"","order":""+add_index+"", "name" : ""+targetApp.name+""};
				exports.localAppData.save(message);
				Log.e("[EDEN][DAO.js] [Mobile][sendUpdateEventToMobile] ADD TO ACCEL!!!!!!!!"+JSON.stringify(message));
					
				Log.d("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] app.accelerators[featuredAccIdx].appDatas.length: "+ app.accelerators[featuredAccIdx].appDatas.length);
				if(app.accelerators[featuredAccIdx].appDatas.length > Config.MAX_APPS_FEATURED){
					app.accelerators[featuredAccIdx].appDatas.splice(Config.MAX_APPS_FEATURED, 1);
					Log.d("[EDEN] [DAO.js] [serverAppData] [revertToRecommendedList] remove last item!!!"); 
				}
			}
			
			if(typeof(cb) == "function") {
				cb();
			}
			
			return true;
		},
		getRecommendedOrder : function(contentId, targetApp){
			this.revertToRecommendedList(contentId, targetApp);
			Log.d("[EDEN][DAO.js][getRecommendedOrder] add_index: " + add_index);
			return add_index;
		},
		addToRecent: function(target, data){
			Log.d("[EDEN][DAO.js][addToRecent] add to recent");
			var recent_index = null;
			if(appList.containsByAppId(data.appId)) { return false; }
			var checkFlag = false;
			for (var i in target.accelerators) {
				for(var j in target.accelerators[i].appDatas) {
					if(target.accelerators[i].appDatas[j].appId == data.appId || target.accelerators[i].appDatas[j].appTizenId == data.appId) {
						target.accelerators[i].appDatas.splice(j, 1);
						var message =  {"updateInfo"  : "REMOVE" ,"type": ""+target.accelerators[i].accId+"","launcherId" : ""+target.id+"","appId": ""+data.appId+"","order":""+j+"", "name" : ""+data.name+""};
						exports.localAppData.save(message);
						Log.e("[EDEN][DAO.js] [Mobile] [sendUpdateEventToMobile]  REMOVE ACC_RECOMMEND!!!!!!!"+JSON.stringify(message));
						checkFlag = true;
						Log.d("[EDEN][DAO.js][addToRecent] duplication! remove "+ data.name);
						break;
					}
				}
				if(checkFlag == true) { break; }
			}
			for (var i in target.accelerators) {
				if(target.accelerators[i].accId == 'RECENT'){
					recent_index = i;
				}
			}
			
			var accTitle = "RECENT";
			var accTitleSID = "UID_SKYPE_RECENT";
			var maximumCnt = Config.MAX_APPS_RECENT;
			if(target.appId == "org.volt.games") {
//				accTitle = "Resume Playing";
//				accTitleSID = "TV_SID_EDEN_RESUME_PLAYING";
				maximumCnt = Config.MAX_GAMES_RECENT;
			}

			if(recent_index == null){
				//APPS
				if(target.hasAccelerators()) {
					if(exports.viewingMgr.isExistViewingAccel(target) == true) {
						Log.d("[EDEN][DAO.js][addToRecent][viewingMgr] exist viewing accelerator ! splice 1 !");
						target.accelerators.splice(1, 0, new AcceleratorData(accTitle, [ data ], { w: 250, h: 250 }, 'RECENT', accTitleSID));
					} else {
						Log.d("[EDEN][DAO.js][addToRecent][viewingMgr] not exist viewing accelerator ! unshift !");
						target.accelerators.unshift(new AcceleratorData(accTitle, [ data ], { w: 250, h: 250 }, 'RECENT', accTitleSID));
						var message =  {"updateInfo"  : "ADD" ,"type": ""+accTitle+"","launcherId" : ""+target.id+"","appId": ""+data.appId+"","order":"0", "name" : ""+data.name+""};
						exports.localAppData.save(message);
						Log.e("[EDEN][DAO.js] [Mobile][sendUpdateEventToMobile] ADD TO RECENT ON FIRST!!!!!"+JSON.stringify(message));
					}
				} else { // nothing
					Log.d("[EDEN][DAO.js][addToRecent][viewingMgr] there is no accelerator! new array !");
					target.accelerators = [ new AcceleratorData(accTitle, [ data ], { w : 250, h : 250 }, 'RECENT', accTitleSID) ];
					var message =  {"updateInfo"  : "ADD" ,"type": ""+accTitle+"","launcherId" : ""+target.id+"","appId": ""+data.appId+"","order":"0", "name" : ""+data.name+""};
					exports.localAppData.save(message);
					Log.e("[EDEN][DAO.js] [Mobile][sendUpdateEventToMobile] ADD TO RECENT ON FIRST there is no accelerator! new array!!!!!"+JSON.stringify(message));
				}
				return true;
			}
			for (var i in target.accelerators[recent_index].appDatas) {
				if (target.accelerators[recent_index].appDatas[i].appId == data.appId) {
					Log.d("[EDEN][DAO.js][addToRecent] app is already existed !!!");
					target.accelerators[recent_index].appDatas.splice(i, 1);
				}else if(i == maximumCnt-1){
					//recent category is full
					Log.d("[EDEN][DAO.js][addToRecent] recent category is full !!!!");
					this.revertToRecommendedList(data.appType, target.accelerators[recent_index].appDatas[i]);
					var appId = target.accelerators[recent_index].appDatas[i].appId;
					var name = target.accelerators[recent_index].appDatas[i].name;
					target.accelerators[recent_index].appDatas.splice(i, 1);
					var message =  {"updateInfo"  : "REMOVE" , "type": "RECENT","launcherId" : ""+target.id+"","appId": ""+appId+"","order":""+i+"", "name" : ""+name+""};
					exports.localAppData.save(message);
					Log.e("[EDEN][DAO.js] [Mobile][sendUpdateEventToMobile] RECENT IS FULL REMOVE LAST RECENT !!!!!"+JSON.stringify(message));
				}
			}
			target.accelerators[recent_index].appDatas.unshift(data);
			var message =  {"updateInfo"  : "ADD" , "type": "RECENT","launcherId" : ""+target.id+"","appId": ""+data.appId+"","order":"0", "name" : ""+data.name+""};
			exports.localAppData.save(message);
			Log.e("[EDEN][DAO.js] [Mobile][sendUpdateEventToMobile]  ADD ACC_RECENT!"+JSON.stringify(message));
//			target.accelerators[0].appDatas.unshift(data);
			return true;
		}
	};
})();

exports.AntennaChannelData = (function() { // 로컬 launcher, accelerator 데이터 관리
	var voltPath = Volt.getAbsolutePath("$APP_DATA/antennaChannelData.txt");
	var req = new ResourceRequest(voltPath);
	return {
		save : function(message) {
			if(Vconf.getInteger("db/homedatacontrol/disclaimer_revised") == 1){
				return;
			}
			req.method = "PUT";
			req.data = AntennaChannelDataList.stringify();
			req.success = function(data, state, response) {
				Log.e("[EDEN] Save AntennaChannelDataList - Success!!!");
				if(message != undefined){
					Log.e("[EDEN][firstScreenInfoForMobile] Start");
					firstScreenInfoForMobile(message);
				}
			};
			req.error = function(response, state, exception) {
				Log.e("[EDEN] Save AntennaChannelDataList - Error!!! " + exception+" / response : "+response);
				
				Log.e('[EDEN] save AntennaChannelDataList status :'+state);
				Log.e('[EDEN] save AntennaChannelDataList exception :'+exception);
				
				 for(var i in response) {
					 Log.e('[EDEN] AntennaChannelDataList response['+i+']:'+response[i]);
				 }
				
			};
			req.process();
		},
		load : function(successCB, errorCB) { // read
			req.method = "GET";
			req.async = false;
			req.success = function(data, state, response) {
				Log.e("[EDEN] load AntennaChannelDataList - Success!!!");
				if(typeof(successCB) == "function") {
					successCB(data, state, response);
				}
			};
			req.error = function(response, state, exception) {
				Log.e("[EDEN] load AntennaChannelDataList - Error!!! " + exception+" / response : "+response);
				
				Log.e('[EDEN] load AntennaChannelDataList status :'+state);
				Log.e('[EDEN] load AntennaChannelDataList  exception :'+exception);
				
				 for(var i in response) {
					 Log.e('[EDEN]  load AntennaChannelDataList ['+i+']:'+response[i]);
				 }
				
				 if(typeof(errorCB) == "function") {
					 errorCB(response, state, exception);
				 }
			};
			req.process();
		}
	};
})();
var ischeck = false;
function firstScreenInfoForMobile (message) {
	var req = new ResourceRequest("$SHARE_DATA/edenLaunchList.txt");
	var launcherInfoJson = new Object();	
	var launcherArray = new Array();
	for(var i = 3; i < appList.size(); i++) {
		var json = new Object();
		json.position = i - 3;
		
		json.id = appList.data[i].id;
		json.isMBR = appList.data[i].isMBR;
		json.mbrSource = appList.data[i].mbrSource;
		json.mbrBrandName = appList.data[i].mbrBrandName;
		
		json.appId = appList.data[i].appId;
		json.appType = appList.data[i].appType;
		json.name = appList.data[i].name;
		json.icon = appList.data[i].launcherNormalIcon;
		json.accelerators = appList.data[i].accelerators;
		
		for (var j in json.accelerators) {
			var title = SIDMgr.getSIDText(json.accelerators[j].title);
			if(title != "undefined" && title != ""){
					json.accelerators[j].titleSID = json.accelerators[j].title;
					json.accelerators[j].title = title;
			}
		}
		
		
		launcherArray.push(json);
		
	}
	Log.e("[EDEN][firstScreenInfoForMobile] launcherArray Data => "+JSON.stringify(launcherArray));
	req.method = "PUT";
	req.data = JSON.stringify(launcherArray);
	req.success = function(data, state, response) {
		Log.e("[EDEN][firstScreenInfoForMobile] Save local data - Success!!!");
		if(message != undefined){
			Log.e("[EDEN][firstScreenInfoForMobile] message " +JSON.stringify(message));
			ex.MessagePort.sendMessage("rcr-device", "firstscreen_info", message);	
			Log.e("[EDEN][sendUpdateEventToMobile]  firstScreenInfoForMobile success");
		}
		
		
	};
	req.error = function(response, state, exception) {
		Log.e("[EDEN][firstScreenInfoForMobile]req.error");
		if(requireLibrary("voltVDUtilBridge") && requireLibrary("voltVDUtilBridge").VDUtil) {
				var testEdenUtilBridge = requireLibrary("voltVDUtilBridge").VDUtil;
				Log.e("[EDEN][firstScreenInfoForMobile] testEdenUtilBridge.edenLaunchListInit();");
				testEdenUtilBridge.edenLaunchListInit();
				Log.e("[EDEN][firstScreenInfoForMobile] ischeck : " + ischeck);
				if(!ischeck){
					ischeck =true;
					Log.e("[EDEN][firstScreenInfoForMobile] ischeck");
					firstScreenInfoForMobile(message);
				}
		}
		
		Log.e("[EDEN][firstScreenInfoForMobile] Save local data - Error!!! " + exception+" / response : "+response);
		Log.e('[EDEN][firstScreenInfoForMobile] getHistoryAppList status :'+state);
		Log.e('[EDEN][firstScreenInfoForMobile]getHistoryAppList exception :'+exception);	
		 for(var i in response) {
			 Log.e('[EDEN][firstScreenInfoForMobile] getHistoryAppList response['+i+']:'+response[i]);
		 }
		
	};
	req.process();
	Log.e("[EDEN][firstScreenInfoForMobile] End");
	
};

exports.localAppData = (function() { // 로컬 launcher, accelerator 데이터 관리
	var voltPath = Volt.getAbsolutePath("$APP_DATA/localAppList.txt");
	var req = new ResourceRequest(voltPath);
	return {
		save : function(message) { // 파일 write
			if(Vconf.getInteger("db/homedatacontrol/disclaimer_revised") == 1){
				Log.e("[EDEN] [DAO.js] [localAppData] #### local data save return!!!!! disclaimer_revised is 1");
				return;
			}
			req.method = "PUT";
			req.data = appList.stringify();
			req.success = function(data, state, response) {
				if(message != undefined){
					Log.e("[EDEN][firstScreenInfoForMobile] Start");
					firstScreenInfoForMobile(message);
				}
				
			};
			req.error = function(response, state, exception) {
				Log.e("[EDEN] Save local data - Error!!! " + exception+" / response : "+response);
				
				Log.e('[EDEN] getHistoryAppList status :'+state);
				Log.e('[EDEN]getHistoryAppList exception :'+exception);
				
				 for(var i in response) {
					 Log.e('[EDEN] getHistoryAppList response['+i+']:'+response[i]);
				 }
				
			};
			req.process();
		},
		load : function(successCB, errorCB) { // read
			req.method = "GET";
			req.async = false;
			req.success = function(data, state, response) {
				Log.e("[EDEN] Load local data - Success!!!");
				if(typeof(successCB) == "function") {
					successCB(data, state, response);
				}
			};
			req.error = function(response, state, exception) {
				Log.e("[EDEN] Load local data - Error!!! " + exception+" / response : "+response);
				
				Log.e('[EDEN]getHistoryAppList status :'+state);
				Log.e('[EDEN] getHistoryAppList exception :'+exception);
				
				 for(var i in response) {
					 Log.e('[EDEN] getHistoryAppList response['+i+']:'+response[i]);
				 }
				
				 if(typeof(errorCB) == "function") {
					 errorCB(response, state, exception);
				 }
			};
			req.process();
		}
	};
})();

exports.PXDBMgr = (function() {
	return {
		VISIBILITY_VISIBLE : "visible",
		VISIBILITY_HIDDEN : "hidden",
		trySetOnChangedCallbackNew : function(cb){
			Log.e("[EDEN] [FOR_PXDB] [trySetOnChangedCallbackNew] @@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@");
			var that = this;
			Volt.setTimeout(function(){
				var ret = ex.PXDBApi.setOnChangedCallbackNew(function(pkgname, web_app_id){
					Log.e("[EDEN] [FOR_PXDB] [setOnChangedCallbackNew] !!!!!!!!!!!!!!!!!!!!!!!!!!!! : "+pkgname + " / " + web_app_id);
					cb(pkgname, web_app_id);
				});
				Log.e("[EDEN] [FOR_PXDB] [trySetOnChangedCallbackNew] result : " + ret);
				if(ret >= 0){
					that.trySetOnChangedCallbackNew = function(){};
				}
			}, 5000);
		},
		updateLaunhcerState : function(appId, visibility){
			var split_id = appId;
			if((appId).indexOf(".") != 0){				
				if(voltapi.WAS.isOpened() == true) {
					var wasAppInfo =  voltapi.WAS.getAppInfo(appId);
					if(wasAppInfo != -3 && wasAppInfo != -1) {
						try{
							split_id = wasAppInfo.app_tizen_id.split(".")[0];
						}catch(e){}
					}
				}
			}else{
				split_id = accelerator_app.appId.split(".")[0];
			}
			
			ex.PXDBApi.updateLauncherState(split_id, visibility);
		},
		getLauncherIcon : function(app) {
			var split_id = "";
			if((app.appId).indexOf(".") != 0){				
				if(voltapi.WAS.isOpened() == true) {
					var wasAppInfo =  voltapi.WAS.getAppInfo(app.appId);
					if(wasAppInfo != -3 && wasAppInfo != -1) {
						try{
							split_id = wasAppInfo.app_tizen_id.split(".")[0];
						}catch(e){}
					}
				}
			}else{
				split_id = app.appId.split(".")[0];
			}
			
			Log.e("[EDEN] [DAO.js] [PXDBMgr] [getLauncherIcon] ---------------------------------split_id " + split_id); //HKua1xxUll
			var pxdb_cursor = new (ex.PXDBCursor.getInstance())();
			try {
//				ex.PXDBApi.selectRequestDirect({"tableName" : "content://com.samsung.tiles/accelerators",  "where" : {"eq" : {"app_pkg_name" : String(split_id)}}, columnList : ["_id", "icon", "icon_unfocused"]}, pxdb_cursor);
				ex.PXDBApi.selectRequestDirect({"tableName" : "content://com.samsung.tiles/accelerators",  "where" : {"app_pkg_name" : String(split_id)}, columnList : ["_id", "icon", "icon_unfocused"]}, pxdb_cursor);
				while(pxdb_cursor.moveNextStep()){	// TODO remove while loop.
					var _id = pxdb_cursor.getIntegerData(0);
					var _icon = pxdb_cursor.getStringData(1);
					var _icon_unfocused = pxdb_cursor.getStringData(2);
					Log.e("[EDEN] [DAO.js] [PXDBMgr] [getLauncherIcon] ---------------------------------_icon " + _icon);
					_icon = String(_icon);
					_icon_unfocused = String(_icon_unfocused);
					if(_icon != ""){
						app.icon = String(_icon);
					}
					if(_icon_unfocused != ""){
						app.downIcon = String(_icon_unfocused);
					}
				}
			}catch(e){}
			pxdb_cursor.close();
			delete pxdb_cursor;	
			if(app.icon === undefined || app.icon == ""){
				app.icon = "/usr/apps/org.volt.firstscreen/bin/first_screen/resource/icon/icon_normal.png";
			}
			if(app.downIcon === undefined || app.downIcon == "" ){
				app.downIcon = "/usr/apps/org.volt.firstscreen/bin/first_screen/resource/icon/icon_unfocused.png";
			}
			Log.e("[EDEN] [DAO.js] [PXDBMgr] [getLauncherIcon]  ---------------------------------_icon1: " + app.icon);
			Log.e("[EDEN] [DAO.js] [PXDBMgr] [getLauncherIcon]  ---------------------------------_icon2: " + app.downIcon);
			
			return app;
		},
		isPartnership : function(app) {
			var isPartnership = false;
			var split_id = "";
			if((app.appId).indexOf(".") != 0){
				if(voltapi.WAS.isOpened() == true) {
					var wasAppInfo =  voltapi.WAS.getAppInfo(app.appId);
					if(wasAppInfo != -3 && wasAppInfo != -1) {
						try{
							split_id = wasAppInfo.app_tizen_id.split(".")[0];
						}catch(e){}
					}
				}
			}else{
				split_id = app.appId.split(".")[0];
			}
			
			var pxdb_cursor = new (ex.PXDBCursor.getInstance())();
			try {
				ex.PXDBApi.selectRequestDirect({"tableName" : "content://com.samsung.tiles/accelerators",  "where" : {"app_pkg_name" : String(split_id)}, columnList : ["_id"]}, pxdb_cursor);
				isPartnership = pxdb_cursor.isEmpty();
			}catch(e){}
			pxdb_cursor.close();
			delete pxdb_cursor;	
			
//			Log.e("[EDEN] [DAO.js] [PXDBMgr] [isPartnership] ---------------------------------split_id " + split_id+" / isPartnership : "+isPartnership);
			return isPartnership;
		},
		sendAppSyncDoneEvent : function() {
			var data = { "edenAppSync" : "done"};
			ex.MessagePort.sendMessage("ContentServiceManager", "CONTENT_SERVICE_ACCELERATOR_SYNC_EVENT_PORT", data);
			Log.e("[EDEN] [DAO.js] [PXDBMgr] [MessagePort] [sendAppSyncDoneEvent] send message to content service manager");
		}
	};
}());

exports.appDataSync = (function() {
	this.isChangedPXDB = false;
	this.isFirstPause = true;
	this.errorMsg;
	this.fromRealApp = false;
	return {
		getChangedPXDB : function() { return isChangedPXDB; },
		setChangedPXDB : function(flag) { isChangedPXDB = flag; },
		getFirstPause : function() { return isFirstPause; },
		setFirstPause : function(flag) { isFirstPause = flag; },
		getFromRealApp : function() { return fromRealApp; },
		setFromRealApp : function(flag) { fromRealApp = flag; },
		initData : function(setDataCB, successCB, preSuccessCB, errorCB) {	// if empty local data.
			setDataCB();
			Log.e("[EDEN] [appDataSync] initData!!!");
			var _this = this;
			this.initRestAsync(function() { // init rest async
				_this._requestServerData(function(data) {
					if(data == false) {
						Log.e("[EDEN] [DAO.js] [appDataSync] [initData] ServerError ! _requestServerData data FALSE! Call errorCB");
						errorCB();
					} else {
						if(typeof(preSuccessCB) == "function") {
							preSuccessCB();
						}
						////////////////////////
						_this._setServerData(data, function(aId, aName, aAppId, aAppType, aAccelerators, aIconObj, aLauncherType, aAction_play_url, aAction_type, aContentId) {
							if("org.volt.games" == aAppId)
							{
								Log.e("[EDEN] [DAO.js] [appDataSync][error] do not add [org.volt.games] agian!!");							
								return;
							}
						
							if (aContentId == 'SAMSUNG_SERVICE1') {
								appList.add(3, new AppData({
									id : aId, 
									name : aName, 
//									title : aName, 
									appId : aAppId, 
									appType : aAppType,
									icon : aIconObj.launcherNormalIcon, 
									downIcon : aIconObj.launcherFocusedIcon, 
									launcherNormalIcon : aIconObj.launcherNormalIcon, 
									launcherFocusedIcon : aIconObj.launcherFocusedIcon, 
									acceleratorNormalIcon : aIconObj.acceleratorNormalIcon,
									launcherType : aLauncherType,
									action_play_url : aAction_play_url, 
									action_type : aAction_type
								}));
								Vconf.setBool("db/firstscreen/changed_by_force", true);
								Log.e("[EDEN] [KOI] [DAO.js] [appDataSync] Vconf.getBool(db/firstscreen/changed_by_force) >>>>>>>>>>>>> "+Vconf.getBool("db/firstscreen/changed_by_force"));
							}
							else {
								appList.push(new AppData({
									id : aId, 
									name : aName, 
//									title : aName, 
									appId : aAppId, 
									appType : aAppType,
									icon : aIconObj.launcherNormalIcon, 
									downIcon : aIconObj.launcherFocusedIcon, 
									launcherNormalIcon : aIconObj.launcherNormalIcon, 
									launcherFocusedIcon : aIconObj.launcherFocusedIcon, 
									acceleratorNormalIcon : aIconObj.acceleratorNormalIcon,
									launcherType : aLauncherType,
									action_play_url : aAction_play_url, 
									action_type : aAction_type
								}));
							}
						}, successCB);
					}
				});
			});
		},
		initRestAsync : function(callback) {
			Log.e("[EDEN] initRestAsync ------ ");
			try {
				voltapi.rest.initAsync(function(restIsOpen) {
					try {
						if(typeof(callback) == 'function') {
							callback();
						}
					} catch (e) {
						Log.e("[EDEN] rest.initAsync Error " + e);
					}
				});
			} catch (e) {
				Log.e("[EDEN] initRestAsync : e : "+ e);
			}
		},
		requestAdConfig : function(callback) {
			Log.e("[EDEN] [appDataSync] Launcher >>> Start requestAdConfig");
			try {
				var firmCode = Vconf.getString('db/comss/infolinkversion');
				var countryCode = Vconf.getString("db/comss/countrycode");
				var modelId = Vconf.getString("db/comss/modelid");
				var vconf_lang = Vconf.getString("db/menu_widget/language");
				var lang = vconf_lang.split('_')[0];
				var resolution = SystemInfo.getIntValue(SystemInfo.KEY_PANEL_RESOLUTION_HEIGHT); // 1179 SYSTEM_INFO_KEY_PANEL_RESOLUTION_HEIGHT
		
				if (resolution != 720) { resolution = 1080; }
				var dateObj = new Date();
				var timestamp = Date.UTC(dateObj.getFullYear(), dateObj.getMonth(), dateObj.getDay(), dateObj.getHours(), dateObj.getMinutes(), dateObj.getSeconds());

				var _this = this;
				voltapi.rest.clearBody();
				voltapi.rest.clearParam();
				voltapi.rest.clearHeader();
				Log.e("[EDEN] [appDataSync] [Launcher] [requestAdConfig] Set smart tv header");
				if(voltapi.rest.setSmartTVHeader(true) != 1 || countryMgr.getIsForCP() == true) {
					Log.e("[EDEN] [appDataSync] [Launcher] [requestAdConfig] setSmartTVHeader ########### ERROR !!!!!!!!!!!!");
					return;
				}
				voltapi.rest.setCache(true);
				voltapi.rest.setParam("countrycode", countryCode);
				voltapi.rest.setParam("modelid", modelId);
				voltapi.rest.setParam("firmcode", firmCode);
				voltapi.rest.setParam("lang", lang);
				voltapi.rest.setParam("resolution", String(resolution));
				voltapi.rest.setParam("timestamp", "" + timestamp);
				Log.e("[EDEN] [appDataSync] [requestAdConfig] param>>> countryCode:" + countryCode + " /modelId:" + modelId + " /firmcode:" + firmCode + " /lang:"  + lang + " /resolution:" + resolution + " /timestamp:" + timestamp);
						
				voltapi.rest.sendAsync("GET", "apps/smarthub/v2/home", function(data, state, response) {
					Log.e("[EDEN] [appDataSync] [requestAdConfig] voltapi.rest.sendAsync");
					try {
						var jsonResult = JSON.parse(data);
						var lastModifiedDate = jsonResult.rsp.lastModifiedDate;
					} catch(e) {
						Log.e("[EDEN] [DAO.js] [appDataSync] [_checkAdConfig] launcher data parsing ON_JS_ERROR :"+e);
						return;
					}
					var latestFeaturedServerVersion = lastModifiedDate;	
					Log.e("[EDEN] [appDataSync] [requestAdConfig] lastModifiedDate " + latestFeaturedServerVersion + ", appList.version : " + appList.version+" / typeof(appList.version) : "+typeof(appList.version));				 
					if (response != undefined && response.headers != undefined &&latestFeaturedServerVersion  != undefined) {
						if (appList.version == latestFeaturedServerVersion) {
							Log.e("[EDEN] [appDataSync] [requestAdConfig] featuredServerVersion is same..!! CALL _checkAdConfig !!");
							_this._checkAdConfig(data, callback); // Check AD config
							return;
						} else {
							_this._checkAdConfig(data, callback); // Check AD config
								appList.version = latestFeaturedServerVersion;
								Log.e("[EDEN] [appDataSync] [requestAdConfig] featuredServerVersion != latestFeaturedServerVersion");							
						}
					}
					Log.e("[EDEN] [appDataSync] requestAdConfig CALL successCB !");
				}, // success
				function(response, state, exception) {
					Log.e("[EDEN] [appDataSync] [Launcher] [requestAdConfig] error callback ########### ERROR !!!!!!!!!!!!");
				}, // error
				function(response, state) { // complete
					if (state !== 'success' || response.state !== 200 || state === 'error') { return; }
				},
				function(request_id) {
					Log.e('[EDEN] [appDataSync]///// Ready[apps/smarthub/v2/home] [requestAdConfig] ');
				});// ready
			} catch (e) {
				Log.e("[EDEN] [appDataSync] ///// [apps/smarthub/v2/home SendAsync [requestAdConfig] Error " + e);
			}
		},
		_requestServerData : function(successCB) { // serverAPI
			Log.e("[EDEN] [appDataSync] Launcher >>> _requestServerData");
			
			try {
				var firmCode = Vconf.getString('db/comss/infolinkversion');
				var countryCode = Vconf.getString("db/comss/countrycode");
				var modelId = Vconf.getString("db/comss/modelid");
				var vconf_lang = Vconf.getString("db/menu_widget/language");
				var lang = vconf_lang.split('_')[0];
				var resolution = SystemInfo.getIntValue(SystemInfo.KEY_PANEL_RESOLUTION_HEIGHT); // 1179 SYSTEM_INFO_KEY_PANEL_RESOLUTION_HEIGHT
		
				if (resolution != 720) { resolution = 1080; }
				var dateObj = new Date();
				var timestamp = Date.UTC(dateObj.getFullYear(), dateObj.getMonth(), dateObj.getDay(), dateObj.getHours(), dateObj.getMinutes(), dateObj.getSeconds());

				var _this = this;
				voltapi.rest.clearBody();
				voltapi.rest.clearParam();
				voltapi.rest.clearHeader();
				Log.e("[EDEN] [appDataSync] [Launcher] Set smart tv header");
				if(voltapi.rest.setSmartTVHeader(true) != 1 || countryMgr.getIsForCP() == true) {
					this.errorMsg = SIDMgr.getSIDText("TV_SID_UNABLE-CONNECT_SAMSUNG_SERVER_TRY_AGIN") || "Unable to connect to the Samsung server.\nPlease try again later.";
					var popupTitle =SIDMgr.getSIDText("COM_SID_ERROR") || "Error";
					/* tv-fix suppressed */;
					Log.e("[EDEN] [appDataSync] [Launcher] setSmartTVHeader ########### ERROR POPUP!!!!!!!!!!!!");
					// need to add defalt launcher data.......
					successCB(false);
					return;
				}
				voltapi.rest.setCache(true);
				
				voltapi.rest.setParam("countrycode", countryCode);
				voltapi.rest.setParam("modelid", modelId);
				voltapi.rest.setParam("firmcode", firmCode);
				voltapi.rest.setParam("lang", lang);
				voltapi.rest.setParam("resolution", String(resolution));
				voltapi.rest.setParam("timestamp", "" + timestamp);
				voltapi.rest.setTimeout(1000, 0);
				Log.e("[EDEN] [appDataSync] [_requestServerData] param>>> countryCode:" + countryCode + " /modelId:" + modelId + " /firmcode:" + firmCode + " /lang:"  + lang + " /resolution:" + resolution + " /timestamp:" + timestamp);
						
				voltapi.rest.sendAsync("GET", "apps/smarthub/v2/home", function(data, state, response) {
					Log.e("[EDEN] [appDataSync] voltapi.rest.sendAsync");
					try {
						var jsonResult = JSON.parse(data);
						var lastModifiedDate = jsonResult.rsp.lastModifiedDate;
					} catch(e) {
						Log.e("[EDEN] [DAO.js] [appDataSync]  launcher data parsing ON_JS_ERROR :"+e);
						return;
					}
					var latestFeaturedServerVersion = lastModifiedDate;	
					Log.e("[EDEN] [appDataSync]  lastModifiedDate " + latestFeaturedServerVersion + ", appList.version : " + appList.version+" / typeof(appList.version) : "+typeof(appList.version));
					 
					if (response != undefined && response.headers != undefined &&latestFeaturedServerVersion  != undefined) {
						//if(typeof(appList.version) == "string") {
						if (appList.version == latestFeaturedServerVersion) {
							Log.e("[EDEN] [appDataSync] [_requestServerData] featuredServerVersion is same..!! CALL _checkAdConfig !!");
							if (!_this.getFromRealApp()) {
								return;
							}
						} else {
									appList.version = latestFeaturedServerVersion;
									Log.e("[EDEN] [appDataSync] [_requestServerData] featuredServerVersion != latestFeaturedServerVersion");							
						}
					}
					Log.e("[EDEN] [appDataSync] _requestServerData CALL successCB ! data : "+data);
					successCB(data);
				}, // success
				function(response, state, exception) {
					Log.e("[EDEN][DAO.js][_requestServerData][KOI] errorCB getFromRealApp : "+_this.getFromRealApp());
					if (!_this.getFromRealApp()) {
						this.errorMsg = SIDMgr.getSIDText("TV_SID_UNABLE-CONNECT_SAMSUNG_SERVER_TRY_AGIN") || "Unable to connect to the Samsung server.\nPlease try again later.";
						var popupTitle =SIDMgr.getSIDText("COM_SID_ERROR") || "Error";
						/* tv-fix suppressed */;
						Log.e("[EDEN] [appDataSync] [Launcher] error callback ########### ERROR POPUP!!!!!!!!!!!!");
					}
					// need to add defalt launcher data.......
					successCB(false);
				}, // error
				function(response, state) { // complete
					_this.setFromRealApp(false);
					Log.e("[EDEN][DAO.js][_requestServerData][KOI] completeCB getFromRealApp : "+_this.getFromRealApp());
					if (state !== 'success' || response.state !== 200 || state === 'error') { return; }
				},
				function(request_id) {
					Log.e('[EDEN] [appDataSync]///// Ready[apps/smarthub/v2/home]');
				});// ready
			} catch (e) {
				Log.e("[EDEN] [appDataSync] ///// [apps/smarthub/v2/home SendAsync Error " + e);
//				this.errorMsg = SIDMgr.getSIDText("TV_SID_UNABLE-CONNECT_SAMSUNG_SERVER_TRY_AGIN") || "Unable to connect to the Samsung server.\nPlease try again later.";
//				messagePopup.show(messagePopup.TYPE_OK, "Error" , this.errorMsg, 0, false);
				//  need to add defalt launcher data.......
				successCB(false);
			}
		},
		_getIsDemoCountry  : function() { // XXX For Demo country.. temp!!!!!!!!!!!!!!!!
			var current = Util.countryMgr.getCountryCode();
//			if(current == "US" || current == "KR" || current == "DE" || current == "GB" || current == "BR" || current == "XA" || current == "XB" || current == "XC") {
			if(current == "XA" || current == "XB" || current == "XC") {
				return true;
			}
			return false;
		},
		_checkAdConfig : function(data, callback) {
			try {
				var result = JSON.parse(data);
				var launchers = result.rsp.launcher;
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [appDataSync] [_checkAdConfig] launcher data parsing ON_JS_ERROR :"+e);
				return;
			}
			try {
				if(result.rsp.AD && result.rsp.AD != undefined) { // TODO check!!!
					appList.setIsSuppportedAD(true);
					if(typeof(callback) == "function") {
						callback();
					}
				} else {
					appList.setIsSuppportedAD(false);
				}
				exports.localAppData.save();
				Log.e("[EDEN] [SERVER] [appDataSync] [_checkAdConfig] ===================result.rsp.AD ? "+result.rsp.AD);
			} catch(e) {
				Log.e("[EDEN] [SERVER] [appDataSync] [_checkAdConfig] ===================result.rsp.AD Error "+e);
			}
		},
		_setServerData : function(data, dataCB, completeCB) {
			Log.e("[EDEN] [DAO.js] [appDataSync] Set server data: " + data);
			var _this = this;
			try {
				var result = JSON.parse(data);
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [appDataSync] [_setServerData] launcher data parsing ON_JS_ERROR :"+e);
				return;
			}
			var launchers = result.rsp.launcher;
			var isDemoCountry = this._getIsDemoCountry();
			Log.e("[EDEN] [SERVER] [appDataSync] ===================isDemoCountry ? "+isDemoCountry);
			try {
				if(result.rsp.AD && result.rsp.AD != undefined) { // TODO check!!!
					appList.setIsSuppportedAD(true);
				} else {
					appList.setIsSuppportedAD(false);
				}
				Log.e("[EDEN] [SERVER] [appDataSync] ===================result.rsp.AD ? "+result.rsp.AD);
			} catch(e) {
				Log.e("[EDEN] [SERVER] [appDataSync] ===================result.rsp.AD Error "+e);
			}
			
			var RESOURCE_PATH = "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/";
			for (var i = 0; i < launchers.length; i++) {
				var content_id = launchers[i].contentId;
				var package_id = launchers[i].packageId;
				
				Log.e("[EDEN] [SERVER] [appDataSync] ---------------------------------------");
				for(var z= 0 in launchers[i]) {
					Log.e("[EDEN] [SERVER] [appDataSync] No."+i+" // features["+z+"] : "+launchers[i][z]);
				}
				
				var iconObj = {
					launcherNormalIcon : "",
					launcherFocusedIcon : "",
					acceleratorNormalIcon : "",
				};
				
				switch (content_id){
				case 'SAMSUNG_SERVICE1':
					if(isDemoCountry == false) {
						Log.e("[EDEN] [SAMSUNG_SERVICE1] [appDataSync] ---------------------------------------launchers[i].apps :; "+launchers[i].apps+" / type : "+typeof(launchers[i].apps));
						if(launchers[i].apps) {
							for (var z = (launchers[i].apps.length - 1); z >= 0; z--) {
								Log.e("[EDEN] [SAMSUNG_SERVICE1] [appDataSync] No."+i+" // launchers[i].apps["+z+"] : "+launchers[i].apps[z].title+" / appId : "+launchers[i].apps[z].appId+"  / url : "+replaceImageUrl(launchers[i].apps[z].icon, 2));
								
								iconObj.launcherNormalIcon = replaceImageUrl(launchers[i].apps[z].icon, 2);
								iconObj.launcherFocusedIcon = replaceImageUrl(launchers[i].apps[z].icon, 1);
								iconObj.acceleratorNormalIcon = replaceImageUrl(launchers[i].apps[z].icon, 3);
								
								dataCB(launchers[i].apps[z].appId, launchers[i].apps[z].title, launchers[i].apps[z].appId, 'web_app', null, iconObj, 'launcher', null, null, content_id);
							}
						}
					}
					break;
				case 'LAUNCHER_APPS':
					if(isDemoCountry == false) {
						Log.e("[EDEN] [LAUNCHER_APPS] [appDataSync] ---------------------------------------launchers[i].apps :; "+launchers[i].apps+" / type : "+typeof(launchers[i].apps));
						if(launchers[i].apps) {
							for(var z= 0 in launchers[i].apps) {
								Log.e("[EDEN] [LAUNCHER_APPS] [appDataSync] No."+i+" // launchers[i].apps["+z+"] : "+launchers[i].apps[z].title+" / appId : "+launchers[i].apps[z].appId+"  / url : "+replaceImageUrl(launchers[i].apps[z].icon, 2));
								
								iconObj.launcherNormalIcon = replaceImageUrl(launchers[i].apps[z].icon, 2);
								iconObj.launcherFocusedIcon = replaceImageUrl(launchers[i].apps[z].icon, 1);
								iconObj.acceleratorNormalIcon = replaceImageUrl(launchers[i].apps[z].icon, 3);
								
								dataCB(launchers[i].apps[z].appId, launchers[i].apps[z].title, launchers[i].apps[z].appId, 'web_app', null, iconObj, 'launcher', null, null, content_id);
										//replaceImageUrl(launchers[i].apps[z].icon), replaceImageUrl(launchers[i].apps[z].logoicon), replaceImageUrl(launchers[i].apps[z].bgicon), 'launcher', null, null);
										//RESOURCE_PATH + 'apps/settings/normal.png', RESOURCE_PATH + 'apps/netflix/normal.png', RESOURCE_PATH + 'apps/sources/eden_launcher_bg_app_n.png', 'launcher', null, null);
							}
						}
					}
					break;
				case 'LAUNCHER_GAMES':
					if(isDemoCountry == false) {
						Log.e("[EDEN] [LAUNCHER_GAMES] [appDataSync] ---------------------------------------launchers[i].games :; "+launchers[i].games+" / type : "+typeof(launchers[i].games, 1));
						if(launchers[i].games) {
							for(var z in launchers[i].games) {
								Log.e("[EDEN] [LAUNCHER_GAMES] [appDataSync] No."+i+" // launchers[i].games["+z+"] : "+launchers[i].games[z].title+" / appId : "+launchers[i].games[z].appId+" / url : "+replaceImageUrl(launchers[i].games[z].icon, 2));
								
								iconObj.launcherNormalIcon = replaceImageUrl(launchers[i].games[z].icon, 2);
								iconObj.launcherFocusedIcon = replaceImageUrl(launchers[i].games[z].icon, 1);
								iconObj.acceleratorNormalIcon = replaceImageUrl(launchers[i].games[z].icon, 3);
								
								dataCB(launchers[i].games[z].appId, launchers[i].games[z].title, launchers[i].games[z].appId, 'game_app', null, iconObj, 'launcher', null, null, content_id);
										//replaceImageUrl(launchers[i].games[z].icon), replaceImageUrl(launchers[i].games[z].logoicon), replaceImageUrl(launchers[i].games[z].bgicon), 'launcher', null, null);
							}
						}
					}
					break;
				case 'APPS':
					iconObj.launcherNormalIcon = RESOURCE_PATH + 'apps/apps/normal.png';
					iconObj.launcherFocusedIcon = RESOURCE_PATH + 'apps/apps/focused.png';
					iconObj.acceleratorNormalIcon = "";
					
					dataCB(content_id, content_id, launchers[i].packageId, 'volt_app', null, iconObj, 'launcher', null, null, content_id);
							//RESOURCE_PATH + 'apps/apps/normal.png',RESOURCE_PATH + 'apps/apps/normal.png', "", 'launcher', null, null);
					panelSupportMgr.setSupportVal("APPS", true);
					break;
				case 'GAMES':
//					var ddrMemorySize = SystemInfo.getIntValue(SystemInfo.KEY_DDR_MEMORY_SIZE);
//					Log.e("[EDEN] [DAO.js] [ServerData] [SYSTEMINFO] [appDataSync] ddrMemorySize : "+ddrMemorySize+" / typeof : "+typeof(ddrMemorySize));
//					if(ddrMemorySize == 3 || ddrMemorySize == 4) {
						iconObj.launcherNormalIcon = RESOURCE_PATH + 'apps/games/normal.png';
						iconObj.launcherFocusedIcon = RESOURCE_PATH + 'apps/games/focused.png';
						iconObj.acceleratorNormalIcon = "";
						
						dataCB(content_id, content_id, launchers[i].packageId, 'volt_app', null, iconObj, 'launcher', null, null, content_id);
								//RESOURCE_PATH + 'apps/games/normal.png', RESOURCE_PATH + 'apps/games/normal.png', "", 'launcher', null, null);
						panelSupportMgr.setSupportVal("GAMES", true);
//					}
					break;
				case 'SMARTTHINGS':
					iconObj.launcherNormalIcon = RESOURCE_PATH + 'ces/smartthings_normal.png';
					iconObj.launcherFocusedIcon = RESOURCE_PATH + 'ces/smartthings_focused.png';
					iconObj.acceleratorNormalIcon = "";
				
					dataCB(content_id, content_id, launchers[i].packageId, 'web_app', null, iconObj, 'launcher', null, null, content_id);
					break;
				case 'FAMILYTV':
					Log.logi("[EDEN][DAO]wanglei :FAMILYTV ");
					iconObj.launcherNormalIcon = RESOURCE_PATH + 'apps/familytv/Family_launcher_icon_normal.png';
					iconObj.launcherFocusedIcon = RESOURCE_PATH + 'apps/familytv/Family_launcher_icon_focused.png';
					iconObj.acceleratorNormalIcon = "";
				
					var title = SIDMgr.getSIDText("TV_SID_CATEGORY_FAMILY_TV") || content_id;
					Log.logi("[EDEN][DAO]wanglei : " + title);
					dataCB(content_id, title, launchers[i].packageId, 'volt_app', null, iconObj, 'launcher', null, null, content_id);
					//dataCB(content_id, content_id, launchers[i].packageId, 'volt_app', null, iconObj, 'launcher', null, null, content_id);
					break;
				case 'SOCCER':
					panelSupportMgr.setSupportVal("SOCCER", true);
					break;
				case 'NEWS_ON':
					panelSupportMgr.setSupportVal("NEWSON", true);
					break;
				case 'MYCONTENT':
					panelSupportMgr.setSupportVal("MYCONTENTS", true);
					break;
				case 'BROWSER':
					iconObj.launcherNormalIcon = RESOURCE_PATH + 'apps/browser/normal.png';
					iconObj.launcherFocusedIcon = RESOURCE_PATH + 'apps/browser/focused.png';
					iconObj.acceleratorNormalIcon = ""; // TODO?
					
					dataCB(content_id, "WEB BROWSER", launchers[i].packageId, 'volt_app', null, iconObj, 'launcher', null, null, content_id);
					//dataCB(content_id, content_id, launchers[i].packageId, 'volt_app', null, RESOURCE_PATH + 'apps/browser.png', RESOURCE_PATH + 'apps/browser.png', "", 'launcher', null, null);
					break;
				case 'LAUNCHER_APPS2':
					if(isDemoCountry == false) {
						Log.e("[EDEN] [LAUNCHER_APPS] [appDataSync] LAUNCHER_APPS2---------------------------------------launchers[i].apps : "+launchers[i].apps+" / type : "+typeof(launchers[i].apps));
						if(launchers[i].apps) {
							for(var z= 0 in launchers[i].apps) {
								Log.e("[EDEN] [LAUNCHER_APPS] [appDataSync] LAUNCHER_APPS2 >> No."+i+" // launchers[i].apps["+z+"] : "+launchers[i].apps[z].title+" / appId : "+launchers[i].apps[z].appId+"  / url : "+replaceImageUrl(launchers[i].apps[z].icon, 2));
								
								iconObj.launcherNormalIcon = replaceImageUrl(launchers[i].apps[z].icon, 2);
								iconObj.launcherFocusedIcon = replaceImageUrl(launchers[i].apps[z].icon, 1);
								iconObj.acceleratorNormalIcon = replaceImageUrl(launchers[i].apps[z].icon, 3);
								
								dataCB(launchers[i].apps[z].appId, launchers[i].apps[z].title, launchers[i].apps[z].appId, 'web_app', null, iconObj, 'launcher', null, null, content_id);
							}
						}
					}
					break;
				default:
					break;
				}
				
				// et PXDB accelerator data
				try {
					this._selectAccelData(package_id, function(pxdbAccData, icon, icon_unfocused) {
						Log.e("[EDEN] [DAO] [_selectAccelData]lyj [appDataSync]------------------------------------------------------------------" + icon);
						
						iconObj.launcherNormalIcon = icon;
						iconObj.launcherFocusedIcon = icon_unfocused;
						iconObj.acceleratorNormalIcon = ""; // TODO?
						
						dataCB(content_id, content_id, features[i].packageId, 'pxdb_app', pxdbAccData, iconObj, 'launcher'); // TODO : need icon path
						//icon, icon_unfocused, "", 'launcher', null, null); // TODO : need icon path
					});
				} catch(e) {
					Log.e("[EDEN] [DAO] [_selectAccelData]lyj [appDataSync]------------------------------------------------------------------ON_JS_ERROR : " + e);
				}
			}
			panelSupportMgr.updateSupportVconf();
			completeCB();
		},
		initSamsungServiceAcceleratorData : function(notifyCB, forAdCb) { // Check REST Open
			Log.e("[EDEN] [initSamsungServiceAcceleratorData] voltapi.rest.m_bOpened : 	"+voltapi.rest.m_bOpened);
			try {
				if(voltapi.rest.m_bOpened) {
					this.updateSamsungServiceAcceleratorData(notifyCB);
					if(typeof(forAdCb) == "function") {
						forAdCb();
					}
				} else {
					var _this = this;
					this.initRestAsync(function() {
						_this.updateSamsungServiceAcceleratorData(notifyCB);
						if(typeof(forAdCb) == "function") {
							forAdCb();
						}
					});
				}
			} catch (e) {
				Log.e("[EDEN] [initSamsungServiceAcceleratorData] catch ERROR !! : "+e);
			}
		},
		updateSamsungServiceAcceleratorData : function(notifyCB) { // Check Launcher
			var _this = this;
			var isContainsApps = appList.containsByAppId("org.volt.apps");
			var isContainsGames = appList.containsByAppId("org.volt.games");
			var isContainsBrowser = appList.containsByAppId("org.tizen.browser");
			
			var current = Util.countryMgr.getCountryCode();
			var cesCondition = (current == "XA" || current == "XB" || current == "XC");
			Log.e("[EDEN] [APPS] [appDataSync] [updateSamsungServiceAcceleratorData] isContainsApps : "+isContainsApps+" / isContainsGames : "+isContainsGames+" / isContainsBrowser : "+isContainsBrowser+" / cesCondition : "+cesCondition);
			
			////////////////////// FOR VIEWING
			var isNeededViewingAccel = false; 
			try {
				isNeededViewingAccel = exports.viewingMgr.isNeededViewingAccel();
				Log.e("[EDEN] [APPS] [appDataSync] [viewingMgr] isNeededViewingAccel : "+isNeededViewingAccel);
			} catch(e) {
				Log.e("[EDEN] [APPS] [appDataSync] [viewingMgr] isNeededViewingAccel ON_JS_ERROR : "+e);
			}
			////////////////////// FOR VIEWING
			
			// FOR APPS
			if(isContainsApps && cesCondition == false) {
				this._requestSamsungServiceAcceleratorData("APPS", function(data) {
					Log.e("[EDEN] [APPS] [appDataSync] [updateSamsungServiceAcceleratorData]-----data : "+data+" / type : "+typeof(data));
					_this._setSamsungServiceAcceleratorData("org.volt.apps", data, notifyCB, isNeededViewingAccel);
				});
			} else if(isContainsApps && cesCondition == true) {
				// FOR CES DUMMY
				Log.e("[EDEN] [APPS] [appDataSync] [updateSamsungServiceAcceleratorData]-----FOR CES DUMMY !!!!!!!");
				this._setCESAcceleratorData("org.volt.apps", notifyCB, current);
			}
			
			// FOR GAMES
			if(isContainsGames) {
				this._requestSamsungServiceAcceleratorData("GAMES", function(data) {
					Log.e("[EDEN] [GAMES] [appDataSync] [updateSamsungServiceAcceleratorData]-----data : "+data+" / type : "+typeof(data));
					_this._setSamsungServiceAcceleratorData("org.volt.games", data, notifyCB, isNeededViewingAccel);
				});
			}
			
			// FOR BROWSER
			if(isContainsBrowser) {
				this._requestSamsungServiceAcceleratorData("BROWSER", function(data) {
					Log.e("[EDEN] [BROWSER] [updateSamsungServiceAcceleratorData]-----data : "+data+" / type : "+typeof(data));
					_this._setSamsungServiceAcceleratorData("org.tizen.browser", data, notifyCB, isNeededViewingAccel); // TODO temp isNeededViewingAccel
				});
			}
		},
		_requestSamsungServiceAcceleratorData : function(contentId, successCB) { // serverAPI
			Log.e("[EDEN] [appDataSync] _requestSamsungServiceAcceleratorData // contentId : "+contentId);
			try {
				var firmCode = Vconf.getString('db/comss/infolinkversion');
				var countryCode = Vconf.getString("db/comss/countrycode");
				var modelId = Vconf.getString("db/comss/modelid");
				var vconf_lang = Vconf.getString("db/menu_widget/language");
				var lang = vconf_lang.split('_')[0];
				var resolution = SystemInfo.getIntValue(SystemInfo.KEY_PANEL_RESOLUTION_HEIGHT); // 1179 SYSTEM_INFO_KEY_PANEL_RESOLUTION_HEIGHT
		
				if (resolution != 720) { resolution = 1080; }
				var dateObj = new Date();
				var timestamp = Date.UTC(dateObj.getFullYear(), dateObj.getMonth(), dateObj.getDay(), dateObj.getHours(), dateObj.getMinutes(), dateObj.getSeconds());

				voltapi.rest.clearBody();
				voltapi.rest.clearParam();
				voltapi.rest.clearHeader();
				Log.e("[EDEN] [appDataSync] Set smart tv header");
				if(voltapi.rest.setSmartTVHeader(true) != 1 || countryMgr.getIsForCP() == true) {
					this.errorMsg = SIDMgr.getSIDText("TV_SID_UNABLE-CONNECT_SAMSUNG_SERVER_TRY_AGIN") || "Unable to connect to the Samsung server.\nPlease try again later.";
					var popupTitle =SIDMgr.getSIDText("COM_SID_ERROR") || "Error";
					/* tv-fix suppressed */;
					Log.e("[EDEN] [appDataSync] [Accelerator] setSmartTVHeader ########### ERROR POPUP!!!!!!!!!!!!");
					return;
				}
				voltapi.rest.setCache(true);
				voltapi.rest.setParam("countrycode", countryCode);
				voltapi.rest.setParam("modelid", modelId);
				voltapi.rest.setParam("firmcode", firmCode);
				voltapi.rest.setParam("lang", lang);
				voltapi.rest.setParam("resolution", String(resolution));
				voltapi.rest.setParam("timestamp", "" + timestamp);
				Log.e("[EDEN] ["+contentId+"] [appDataSync] [_requestSamsungServiceAcceleratorData] param>>> countryCode:" + countryCode + " /modelId:" + modelId + " /firmcode:" + firmCode + " /lang:"  + lang + " /resolution:" + resolution + " /timestamp:" + timestamp);
						
				voltapi.rest.sendAsync("GET", "apps/smarthub/v1/accelerator/"+contentId, function(data, state, response) {
					Log.e("[EDEN] [appDataSync] voltapi.rest.sendAsync ==> apps/smarthub/v1/accelerator/"+contentId);
					var latestFeaturedServerVersion = response.headers.ETag;
					Log.e("[EDEN] [appDataSync] ["+contentId+"] latestFeaturedServerVersion " + latestFeaturedServerVersion);
					
					// TODO appList.isSuppportedAD = data.AD~~~;
					if (response != undefined && response.headers != undefined && response.headers.ETag != undefined) {
						//if(typeof(appList.version) == "string") {
						if(appList.acceleETag[contentId] != latestFeaturedServerVersion){
							Log.e("[EDEN][appDataSync][_requestSamsungServiceAcceleratorData]["+contentId+"] featuredServerVersion != latestFeaturedServerVersion, update!");
							appList.acceleETag[contentId] = latestFeaturedServerVersion;
							Log.e("[EDEN][appDataSync][_requestSamsungServiceAcceleratorData]["+contentId+"] contentId... : "+appList.acceleETag[contentId]+" / apps : "+appList.acceleETag['APPS']+" / games : "+appList.acceleETag['GAMES']+" / browser : "+appList.acceleETag['BROWSER']);
						
						}else{
							Log.e("[EDEN][appDataSync][_requestSamsungServiceAcceleratorData]["+contentId+"] appListETag == lastETag!!");
							return;
						}
					}
					successCB(data);
				}, // success
				function(response, state, exception) {
					Log.e('[EDEN] [appDataSync] ///// Accelerator >>> ERROR >>> error[apps/smarthub/v1/accelerator/'+contentId);
				}, // error
				function(response, state) { // complete
					Log.e('[EDEN] [appDataSync] ///// Accelerator >>> COMPLETE >>> complete[apps/smarthub/v1/accelerator/'+contentId);

					if (state !== 'success' || response.state !== 200 || state === 'error') { return; }
				},
				function(request_id) {
					Log.e('[EDEN] [appDataSync] ///// Accelerator >>> READY >>> Ready[apps/smarthub/v1/accelerator/'+contentId);
				});// ready
			} catch (e) {
				Log.e("[EDEN] [appDataSync] ///// [apps/smarthub/v1/accelerator/"+contentId+" SendAsync Error " + e);
			}
		},
		_setSamsungServiceAcceleratorData : function(appId, data, notifyCB, isNeededViewingAccel) {
			isNeededViewingAccel = isNeededViewingAccel || false;
			var result = JSON.parse(data);
			var accelerator = result.rsp.accelerator;
			Log.d("[EDEN][SERVER][appDataSync] [setSamsungServiceAcceleratorData] >>> accelerator : "+accelerator+" / type : "+typeof(accelerator)+" / length : "+accelerator.length);
			var contentId = null;
			var appType = null;
			var isGame = false;
			var isBrowser = false;
			
			switch (appId) {
			case "org.volt.apps":
				contentId = "APPS";
				appType = "web_app";
				break;
			case "org.volt.games":
				contentId = "GAMES";
				appType = "game_app";
				isGame = true;
				break;
			case "org.tizen.browser":		
				contentId = "BROWSER";
				appType = "bookmark";
				isBrowser = true;
				break;
			default:
				return;
				break;
			}
			if(accelerator.length <= 0) {
				// no accelerator data
				Log.d("[EDEN][SERVER] [appDataSync] [setSamsungServiceAcceleratorData] appId : "+appId+" / NO ACCELERATOR DATA!");
			} else {
				// add accelerator data
				var appData = appList.getByAppId(appId);
				var newAccDatasArr = [];
				var originalAccDatasArr = []; // for saving serverAppData
				
				var otherSection = null;
				var iter = appData.sectionIterator();
				while(iter.hasNext()) {
					var sectionData = iter.next();
					if(sectionData.accId != "SERVER") {
						otherSection = sectionData;
						Log.e("[EDEN] [appDataSync] [_setSamsungServiceAcceleratorData] FIND other section ! otherSection.accId : "+otherSection.accId);
						break;
					}
				}
				
				for(var i = 0 in accelerator) { // create accelerator app data!!			
					var _appId = accelerator[i].appId;
					if(isBrowser == true) {
						_appId = accelerator[i].url;
					}
					
					var originalPushAppData = new AppData({
						id : accelerator[i].appId, 
						name : accelerator[i].title, 
//						title : accelerator[i].title,
						appId : _appId, 
						appType : appType,
						accelerators : null,
						launcherNormalIcon : replaceImageUrl(accelerator[i].icon, 2, isGame, isBrowser),
						launcherFocusedIcon : replaceImageUrl(accelerator[i].icon, 1, isGame, isBrowser),
						acceleratorNormalIcon : replaceImageUrl(accelerator[i].icon, 3, isGame, isBrowser),
						launcherType : 'launcher',
					});
					
					if(isBrowser == true) {
						originalPushAppData.title = accelerator[i].title;
						Log.e("[EDEN] [appDataSync] [_setSamsungServiceAcceleratorData] BROWSER!!!!!!!!!! originalPushAppData.title : "+originalPushAppData.title);
					}
					
					originalAccDatasArr.push(originalPushAppData);

					var accImgPath = replaceImageUrl(accelerator[i].icon, 3, isGame, isBrowser);
					Log.e("[EDEN] [appDataSync] [_setSamsungServiceAcceleratorData] # "+i+" accelerator[i].appId : "+accelerator[i].appId+" / accelerator[i].title : "+accelerator[i].title+" / accImgPath : "+accImgPath);
					
					// check duplication... Launcher OR other Section..
					var isExistLauncher = appList.containsByAppId(accelerator[i].appId);
					Log.e("[EDEN][appDataSync] accelerator[i].appId - " + accelerator[i].appId); 
					var isExistRecent = false;
					Log.e("[EDEN] [appDataSync] [_setSamsungServiceAcceleratorData] ======= isExistLauncher : "+isExistLauncher+" / isExistRecent : "+isExistRecent);
					if(isExistLauncher == false && otherSection != null) {
						////// Find appData in Recent (=otherSection)
						var accIter = otherSection.iterator();
						while(accIter.hasNext()) {
							var accData = accIter.next();
							Log.e("[EDEN] [appDataSync] [_setSamsungServiceAcceleratorData] [Find appData in Recent] finding "+accelerator[i].appId+" ............... accData.appId : "+accData.appId);
							// Find dulication in other accelerator
							if(accData.appId == accelerator[i].appId) {
								isExistRecent = true;
								Log.e("[EDEN] [appDataSync] [_setSamsungServiceAcceleratorData] [Find appData in Recent] FIND!!!!!!!! isExistRecent TRUE!!!!!!!!!!!! isExistRecent : "+isExistRecent);
								break;
							}
						}
					}
					
					var newAccPushAppData = new AppData({
						id : accelerator[i].appId, 
						name : accelerator[i].title,
//						title : accelerator[i].title,
						appId : _appId,
						appType : appType,
						accelerators : null,
						launcherNormalIcon : replaceImageUrl(accelerator[i].icon, 2, isGame, isBrowser),
						launcherFocusedIcon : replaceImageUrl(accelerator[i].icon, 1, isGame, isBrowser),
						acceleratorNormalIcon : replaceImageUrl(accelerator[i].icon, 3, isGame, isBrowser),
						launcherType : 'launcher',
					});
					
					if(isBrowser == true) {
						newAccPushAppData.title = accelerator[i].title;
						Log.e("[EDEN] [appDataSync] [_setSamsungServiceAcceleratorData] BROWSER!!!!!!!!!! newAccPushAppData.title : "+newAccPushAppData.title);
					}
					if(isExistLauncher == false && isExistRecent == false) { // check duplication... Launcher OR other Section..
//						newAccDatasArr.push(new AppData(accelerator[i].appId, accelerator[i].title, accelerator[i].appId, appType, null, replaceImageUrl(accelerator[i].icon, true), replaceImageUrl(accelerator[i].icon, false), 'launcher'));					
						newAccDatasArr.push(newAccPushAppData);
					}
					
					/*
					 * TODO
					 * accelerator[i].launcherApp --------> true OR false
					 */
					Log.e("[EDEN] [appDataSync] [_setSamsungServiceAcceleratorData] [CHECK] title : "+accelerator[i].title+" / appId : "+accelerator[i].appId+" / launcherApp : "+accelerator[i].launcherApp);
				}
				// save server original accelerator app data
				exports.serverAppData.setServerAppData(contentId, originalAccDatasArr); 
				exports.serverAppData.save();
				///////////////////////////////////////////////////// make accelerator
				var isExistServerAccelerator = false;
				var iter = appData.sectionIterator();
				while(iter.hasNext()) {
					var sectionData = iter.next();
					Log.e("[EDEN] [appDataSync] [_setSamsungServiceAcceleratorData] appId : "+appId+" / iter -> sectionData.accId : "+sectionData.accId+" / title : "+sectionData.title);
					if(sectionData.accId == "SERVER") { // exist recommended section
						Log.e("[EDEN] [appDataSync] [_setSamsungServiceAcceleratorData] appId : "+appId+" / FIND SERVER section!");
						isExistServerAccelerator = true;
						sectionData.appDatas = newAccDatasArr; // update
					}
				}
				
				var width = 250;
				var accTitle = "Recommended Apps";
				var accTitleSID = "TV_SID_EDEN_RECOMMENDED_APPS";
				if(contentId == "GAMES") {
					accTitle = "Recommended Games";
					accTitleSID = "TV_SID_GAMES_MSG_RECOMMENDED_GAMES";
				}else if(contentId == "BROWSER") {
					accTitle = "Recommended For You"; 
					accTitleSID = "TV_SID_EDEN_RECOMMENDED_FOR_YOU"; 
					width = 444;
				}
				
				if(isExistServerAccelerator == false) { // not exist recommeded section -> need to create
					if(appData.accelerators == null) { // nothing
						appData.accelerators = [ new AcceleratorData(accTitle, newAccDatasArr, { w : width, h : 250 }, 'SERVER', accTitleSID) ];
					} else {
						appData.accelerators.push(new AcceleratorData(accTitle, newAccDatasArr, { w : width, h : 250 }, 'SERVER', accTitleSID));
					}
					Log.e("[EDEN] [appDataSync] [_setSamsungServiceAcceleratorData] appId : "+appId+" / CREATE SERVER section!");
					
					/////////////////////////////////////////////////////////////////////////////// FOR VIEWING
					if(isNeededViewingAccel == true) {
						Log.e("[EDEN] [appDataSync] [viewingMgr] [_setSamsungServiceAcceleratorData] appId : "+appId+" / isNeededViewingAccel TRUE!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!");
						exports.viewingMgr.addViewingAccelToLauncherAccel(appData);
					}
					/////////////////////////////////////////////////////////////////////////////// FOR VIEWING
				}
				exports.localAppData.save();
				if(typeof(notifyCB) == 'function'){
					Log.d("[EDEN][DAO.js][appDataSync][setSamsungServiceAcceleratorData] appId : " + appId);
					notifyCB(appId);
				}
			}
		},
		_selectAccelData : function(_packageId, _completeCB, retry) {
			// TODO : check PXDB ready
			var appData = appList.getByAppId(_packageId);
			var split_id = _packageId;
			var full_id = _packageId;
			var version = "1.0.0"; // temp
			var _icon = "";
			var _icon_unfocused = "";
			var hasDisplayTime = false;
			if(voltapi.WAS.isOpened() == true) {
				var wasAppInfo =  voltapi.WAS.getAppInfo(_packageId);
				if(wasAppInfo != -3 && wasAppInfo != -1) {
					split_id = wasAppInfo.app_package_name;
					full_id = wasAppInfo.app_tizen_id;
					version = wasAppInfo.app_version;
					Log.e("[DAO] 2> _packageId : "+_packageId+" / split_id : "+split_id+" / app_version : "+version);
				}
			}else{
				Log.e("[DAO] [_selectAccelData] ----- retry" + _packageId + " " + retry);
				var retry = retry || 0;
				var that = this;
				if(retry < 10){
					Volt.setTimeout(function(){
						Log.e("[DAO] [_selectAccelData] ----- start retry " + _packageId);
						that._selectAccelData(_packageId, _completeCB, retry + 1);
					}, 5000);
				}
				return;
			}
			
			//if(_packageId == "3201512006785"){
			//	split_id = "org.tizen.ignition";
			//}
			
			////// TODO for temp
			if(full_id == "5ttvC1I3NT.IoTService" || split_id == "5ttvC1I3NT.IoTService" || full_id == "I6lzlnBIOB.IoTService" || split_id == "I6lzlnBIOB.IoTService") {
				try {
					var appVersionArr = version.split(".");
					version = Number(appVersionArr[0]);
					if(version <= 1) {
						Log.e("[EDEN] [IoTMgr] PXDB Data Select keep going!--------------- ");
					} else {
						Log.e("[EDEN] [IoTMgr] PXDB Data Select returen!--------------- ");
						return;
					}
				} catch(e) {
					Log.e("[EDEN] [IoTMgr] PXDB Data Select ON_JS_ERROR returen!--------------- "+e);
					return;
				}
			}
			
			Log.e("[DAO] [_selectAccelData] -------------------------------------------------------------------------------------------- start / _packageId : "+split_id);
			try {
				var pxdb_cursor = new (ex.PXDBCursor.getInstance())();
				var accArray = [];
				var isPartnership = false;
				try {
//					Log.e("[DAO] [_selectAccelData] lyj 1");
//					ex.PXDBApi.selectRequestDirect({"tableName" : "content://com.samsung.tiles/accelerators",  "where" : {"eq" : {"app_pkg_name" : String(split_id)}}, columnList : ["_id", "icon", "icon_unfocused"]}, pxdb_cursor);
					ex.PXDBApi.selectRequestDirect({"tableName" : "content://com.samsung.tiles/accelerators",  "where" : {"app_pkg_name" : String(split_id)}, columnList : ["_id", "icon", "icon_unfocused"]}, pxdb_cursor);
//					Log.e("[DAO] [_selectAccelData] lyj 2");
					if(pxdb_cursor.isEmpty()) {
						// Not exist pxdb data
						Log.d("[EDEN] [DAO.js] [_selectAccelData] isPartnership // pxdb_cursor.isEmpty() -> true!! / full_id : "+full_id);
					} else {
						// Exist pxdb data
						isPartnership = true;
						while(pxdb_cursor.moveNextStep()){
							var _id = pxdb_cursor.getIntegerData(0);
							_icon = pxdb_cursor.getStringData(1);
							_icon_unfocused = pxdb_cursor.getStringData(2);
							
							if(_icon === undefined){
								_icon = "";
							}
							if(_icon_unfocused === undefined){
								_icon_unfocused = "";
							}
//						Log.e("[DAO] [_selectAccelData] --_icon "+ _icon);
							var section_cursor = new (ex.PXDBCursor.getInstance())();
//						ex.PXDBApi.selectRequestDirect({"tableName" : "content://com.samsung.tiles/sections",  "where" : {"eq" : {"accelerator_id" : String(_id)} } , columnList : ["_id", "title"]}, section_cursor);
							ex.PXDBApi.selectRequestDirect({"tableName" : "content://com.samsung.tiles/sections",  "where" : {"accelerator_id" : String(_id) } , columnList : ["_id", "title", "position"], "order":"position ASC"}, section_cursor);
							if(section_cursor.isEmpty()){
								Log.e("!!!!!!!!!!!!!!!!! isEmpty");
								if(split_id == 'RN1MCdNq8t'){
									Log.i('[EDEN] [DAO.js] [_selectAccelData]false');
									netFlixCopyBk.setIsCopyBk(false);
								}
								try{
									_completeCB(accArray, "", "", hasDisplayTime, isPartnership);
								}catch(e){}
															
								section_cursor.close();
								delete section_cursor;
								pxdb_cursor.close();
								delete pxdb_cursor;								
								return;
							}
							for(var i = 0; section_cursor.moveNextStep() == true; i++){
								if(split_id == 'RN1MCdNq8t' && netFlixCopyBk.getIsCopyBk() ==  false){
									Log.i('[EDEN] [DAO.js] [_selectAccelData]true');
									netFlixCopyBk.setIsCopyBk(true);
								}
								var section_id = section_cursor.getIntegerData(0);
								var section_title = section_cursor.getStringData(1);
								var section_position = section_cursor.getIntegerData(2);
								
								Log.e("[DAO] [_selectAccelData]section_id : "+section_id+" / section_title : "+section_title+ "/ section_position:" + section_position);
								var accData = new AcceleratorData(section_title, [], {h : 250});
								
								var tiles_cursor = new (ex.PXDBCursor.getInstance())();
								var tiles_data = [];
								var tiles_detail = [];
								try {
									var currTimestamp = Math.floor(new Date().getTime() / 1000);
									ex.PXDBApi.selectRequestDirect({	"tableName" : "content://com.samsung.tiles/tiles", 
										"where" : {"section_id" : String(section_id)}, 
										columnList : ["_id", "image_path", "action_play_url", 'action_type', 'display_from', 'display_until', 'title', 'subtitle', 'is_playable', 'image_ratio', 'image_url', 'width'], 
										"order" : "position ASC"}, tiles_cursor);
//								ex.PXDBApi.selectRequestDirect({	"tableName" : "content://com.samsung.tiles/tiles", 
//									"where" : {"eq" : {"section_id" : String(section_id)}}, 
//									columnList : ["_id", "image_url", "action_play_url", 'action_type'], 
//									"order" : "position ASC"}, tiles_cursor);
//								ex.PXDBApi.selectRequestDirect({	"tableName" : "content://com.samsung.tiles/tiles", 
//																"where" : {
//																			"eq" : {"section_id" : String(section_id)},	// equal
//																			"ge" : {"display_from" :  "1422766700"},	// grater than or equal
//																			"le" : {"display_until" :  "1422766700"}},  // less than or equal
//																columnList : ["_id", "image_url", "action_play_url", 'action_type'], 
//																"order" : "position ASC"}, tiles_cursor);
									for(var j = 0; tiles_cursor.moveNextStep() == true; j++){
										var tiles_id = tiles_cursor.getIntegerData(0);
										var tiles_image_path = tiles_cursor.getStringData(1);
										var action_url = tiles_cursor.getStringData(2);
										var action_type  = tiles_cursor.getStringData(3);
										var display_from = tiles_cursor.getIntegerData(4);
										var display_until  = tiles_cursor.getIntegerData(5);
										var title = tiles_cursor.getStringData(6);
										var subtitle = tiles_cursor.getStringData(7);
										var isPlayable = tiles_cursor.getIntegerData(8);
										var image_ratio = tiles_cursor.getStringData(9);
										var tiles_image_url = tiles_cursor.getStringData(10);
										var width = tiles_cursor.getIntegerData(11);
										
										Log.e("[DAO] [_selectAccelData]     j "+j+" / tiles_image_path : "+tiles_image_path+" / action_url : "+action_url + " / image_path : " + tiles_image_url);
										
										if(tiles_image_path == "" || tiles_image_path === undefined){
											Log.e("[DAO] [_selectAccelData]  NoImage !  " + split_id);
											continue;
											tiles_image_path = tiles_image_url;
										}
										Log.e("[DAO] [_selectAccelData]  after   j "+j+" / tiles_image_path : "+tiles_image_path+" / action_url : "+action_url + " / image_path : " + tiles_image_url);
										var tmpApp = new AppData({id : tiles_id + i, name : tiles_id + i, appId : full_id, appType : 'pxdb_app', icon : tiles_image_path, launcherType : 'launcher', action_play_url : action_url, 'action_type' : action_type});
										tmpApp.display_from = display_from == 0 ? undefined : display_from;
										tmpApp.display_until = display_until == 0 ? undefined : display_until;
										tmpApp.title = title == "" ? undefined : title;
										tmpApp.subtitle = subtitle == "" ? undefined : subtitle;
										tmpApp.isPlayable = isPlayable;
										if(tmpApp.display_from != undefined || tmpApp.display_until != undefined){
											hasDisplayTime = true;
										}
										if(image_ratio !== undefined){
											var ratioMap = {"2by3" : {w:166, h:250}, "1by1" : {w:250, h:250}, "4by3" : {w:333, h:250}, "16by9" : {w:444, h:250}};
											tmpApp.iconSize = ratioMap[image_ratio];
										}
										if(width != 0){
											tmpApp.iconSize = {w:width, h:250};
											//tmpApp.iconSize.w = width;
										}
										tmpApp.print();
										accData.push(tmpApp);
									}
									accArray[i] = accData;
								}catch(e1) {
									Log.e("[DAO] [_selectAccelData] section_id PXDB error : "+e1);
								}
								tiles_cursor.close();
								delete tiles_cursor;
							}
							section_cursor.close();
							delete section_cursor;
						}
					}
				} catch(e2) {
					Log.e("[DAO] [_selectAccelData] app_pkg_name PXDB error : "+e2);
				}
				if(accArray.length > 0) {
					try {
						if(appData.appType == "web_app" || appData.appType == "game_app") {
							var isNeededViewingAccel = exports.viewingMgr.isNeededViewingAccel();
							Log.e("[EDEN] [DAO] [_selectAccelData] [viewingMgr] isNeededViewingAccel : "+isNeededViewingAccel+" / before >> accArray.length : "+accArray.length);
							if(isNeededViewingAccel == true) {
								Log.e("[EDEN] [DAO] [_selectAccelData] [viewingMgr] ADD viewing accel !! name >> "+appData.name);
								exports.viewingMgr.addViewingAccelToAccArray(appData, accArray);
								Log.e("[EDEN] [DAO] [_selectAccelData] [viewingMgr] after >> accArray.length : "+accArray.length);
							}
						}
					} catch(e) {
						Log.e("[EDEN] [DAO.js] [_selectAccelData] [viewingMgr] ON_JS_ERROR : "+e);
					}
					Log.d("[EDEN] [DAO.js] [_selectAccelData] isPartnership ---> "+isPartnership+" / full_id : "+full_id);
					_completeCB(accArray, _icon, _icon_unfocused, hasDisplayTime, isPartnership);
				}
				pxdb_cursor.close();
				delete pxdb_cursor;
			} catch(e) {
				Log.e("[DAO] [_selectAccelData] PXDB error : "+e);
			}
		},
		updatePxdbData : function(changedCallback, lastCallback, liveTVCallback) {
			var iter = appList.iterator();
			var isChanged = false;
			if(typeof(changedCallback) != "function") {
				changedCallback = function(){};
			}
			if(typeof(liveTVCallback) != "function"){
				liveTVCallback = function(){};
			}
			while(iter.hasNext()) {
				var appData = iter.next();
				if(appData.id == "STB"){
					Log.e("[LiveTV][updatePxdbData] Call onLiveTVEvent");
					liveTVCallback("updatepxdb", appData.appId);
					appData.originalAcels = null;
					appData.isCallback = false;
				}else{
				this._selectAccelData(appData.appId, function(data, icon, icon_unfocused, hasDisplayTime, isPartnership){ // ex : "HKua1xxUll.SampleAppWebTV"
					Log.e("[DAO] [updatePxdbData] --------------- " + icon + " " + icon_unfocused);
					if( icon != "" ){
						appData.icon = String(icon);
					}
					appData.hasDisplayTime = hasDisplayTime;
					if( icon_unfocused != ""){
						appData.downIcon = String(icon_unfocused);
					}
					appData.isPartnership = isPartnership;
					Log.d("[EDEN] [DAO.js] [updatePxdbData] [_selectAccelData] isPartnership --------------- " + isPartnership);
					appData.accelerators = data;
					appData.originalAcels = null;
					appData.isCallback = false;
					appList.update(appData.appId, appData); // update accelerator
					changedCallback(appData.appId);
					if(isChanged == false) { isChanged = true;}
				});
				}
			}
			if(isChanged){
				if(typeof(lastCallback) == "function") {
					lastCallback();
				}
			}
		},
		updatePxdbDataByAppId : function(appId, changedCallback, lastCallback, liveTVCallback) {
			var appData = appList.getByAppId(appId);
			Log.e("[DAO][updatePxdbDataByAppId] [FOR_PXDB] START !!!!!!!  appId : "+appId);
			if (appId.split('_')[0] == 'livetv') {  // livetv_dish 로 들어옴
				Log.e("[LiveTV][DAO.js] appId is for LiveTV!!!");
				appData = appList.getById("STB");
			}
			if(appData === undefined){
				return;
			}
			var isChanged = false;
			if(typeof(changedCallback) != "function") {
				changedCallback = function(){};
			}
			if(typeof(liveTVCallback) != "function"){
				liveTVCallback = function(){};
			}
			if(appData.appId == "STB" || appData.id == "STB"){
				Log.e("[LiveTV][updatePxdbDataByAppId] Call onLiveTVEvent");
				liveTVCallback("updatepxdb", appData.appId);
				appData.originalAcels = null;
				appData.isCallback = false;
			}else{
				Log.e("[DAO][updatePxdbDataByAppId] [FOR_PXDB] CALL  !!!!!!! _selectAccelData  appId : "+appId);
				this._selectAccelData(appData.appId, function(data, icon, icon_unfocused, hasDisplayTime, isPartnership){ // ex : "HKua1xxUll.SampleAppWebTV"
					Log.e("[DAO] [updatePxdbDataByAppId] [FOR_PXDB] --------------- " + icon + " " + icon_unfocused);
					if( icon != "" ){
						appData.icon = String(icon);
					}
					appData.hasDisplayTime = hasDisplayTime;
					if( icon_unfocused != ""){
						appData.downIcon = String(icon_unfocused);
					}
					appData.isPartnership = isPartnership;
					Log.d("[EDEN] [DAO.js] [updatePxdbDataByAppId] [_selectAccelData] isPartnership --------------- " + isPartnership);
					appData.accelerators = data;
					appData.originalAcels = null;
					appData.isCallback = false;
					appList.update(appData.appId, appData); // update accelerator
					changedCallback(appData.appId);
					if(isChanged == false) { isChanged = true;}
				});
			}
			if(isChanged){
				if(typeof(lastCallback) == "function") {
					lastCallback();
				}
			}
		},
		_setCESAcceleratorData : function(appId, notifyCB, code) {
			var accelerator = [];
			Log.d("[EDEN][SERVER][appDataSync] [_setCESAcceleratorData] appId : "+appId +" /  code : "+code+" // _setCESAcceleratorData !!!!!!!!");
			accelerator = this._setCESData(accelerator, code);
			Log.d("[EDEN][SERVER][appDataSync] [_setCESAcceleratorData] >>> accelerator : "+accelerator+" / type : "+typeof(accelerator)+" / length : "+accelerator.length+" / code : "+code);
			var contentId = null;
			var appType = null;
			var isGame = false;
			var isBrowser = false;
			switch (appId) {
			case "org.volt.apps":
				contentId = "APPS";
				appType = "web_app";
				break;
			default:
				return;
				break;
			}
			if(accelerator.length <= 0) {
				// no accelerator data
				Log.d("[EDEN][SERVER] [appDataSync] [_setCESAcceleratorData] appId : "+appId+" / NO ACCELERATOR DATA!");
			} else {
				// add accelerator data
				var appData = appList.getByAppId(appId);
				var newAccDatasArr = [];
				var originalAccDatasArr = []; // for saving serverAppData
				
				var otherSection = null;
				var iter = appData.sectionIterator();
				while(iter.hasNext()) {
					var sectionData = iter.next();
					if(sectionData.accId != "SERVER") {
						otherSection = sectionData;
						Log.e("[EDEN] [appDataSync] [_setCESAcceleratorData] FIND other section ! otherSection.accId : "+otherSection.accId);
						break;
					}
				}
				
				for(var i = 0 in accelerator) { // create accelerator app data!!
					originalAccDatasArr.push(new AppData({
						id : accelerator[i].appId, 
						name : accelerator[i].title, 
						appId : accelerator[i].appId, 
						appType : appType,
						accelerators : null,
						launcherNormalIcon : accelerator[i].launcherNormalIcon,
						launcherFocusedIcon : accelerator[i].launcherFocusedIcon,
						acceleratorNormalIcon : accelerator[i].acceleratorNormalIcon,
						launcherType : 'launcher',
					}));

					var accImgPath = replaceImageUrl(accelerator[i].icon, 3, isGame, isBrowser);
					Log.e("[EDEN] [appDataSync] [_setCESAcceleratorData] # "+i+" accelerator[i].appId : "+accelerator[i].appId+" / accelerator[i].title : "+accelerator[i].title+" / accImgPath : "+accImgPath);
					
					// check duplication... Launcher OR other Section..
					var isExistLauncher = appList.containsByAppId(accelerator[i].appId);
					var isExistRecent = false;
					if(isExistLauncher == false && otherSection != null) {
						////// Find appData in Recent (=otherSection)
						var accIter = otherSection.iterator();
						while(accIter.hasNext()) {
							var accData = accIter.next();
							Log.e("[EDEN] [appDataSync] [_setCESAcceleratorData] [Find appData in Recent] finding "+accelerator[i].appId+" ............... accData.appId : "+accData.appId);
							// Find dulication in other accelerator
							if(accData.appId == accelerator[i].appId) {
								isExistRecent = true;
								Log.e("[EDEN] [appDataSync] [_setCESAcceleratorData] [Find appData in Recent] FIND!!!!!!!! isExistRecent TRUE!!!!!!!!!!!! isExistRecent : "+isExistRecent);
								break;
							}
						}
					}
					
					// TODO browser
					if(isExistLauncher == false && isExistRecent == false) { // check duplication... Launcher OR other Section..
//						newAccDatasArr.push(new AppData(accelerator[i].appId, accelerator[i].title, accelerator[i].appId, appType, null, replaceImageUrl(accelerator[i].icon, true), replaceImageUrl(accelerator[i].icon, false), 'launcher'));					
						newAccDatasArr.push(new AppData({
							id : accelerator[i].appId, 
							name : accelerator[i].title, 
							appId : accelerator[i].appId, 
							appType : appType,
							accelerators : null,
							launcherNormalIcon : accelerator[i].launcherNormalIcon,
							launcherFocusedIcon : accelerator[i].launcherFocusedIcon,
							acceleratorNormalIcon : accelerator[i].acceleratorNormalIcon,
							launcherType : 'launcher',
						}));
					}
				}
				// save server original accelerator app data
				exports.serverAppData.setServerAppData(contentId, originalAccDatasArr); 
				exports.serverAppData.save();
				///////////////////////////////////////////////////// make accelerator
				var isExistServerAccelerator = false;
				var iter = appData.sectionIterator();
				while(iter.hasNext()) {
					var sectionData = iter.next();
					Log.e("[EDEN] [appDataSync] [_setCESAcceleratorData] appId : "+appId+" / iter -> sectionData.accId : "+sectionData.accId+" / title : "+sectionData.title);
					if(sectionData.accId == "SERVER") { // exist recommended section
						Log.e("[EDEN] [appDataSync] [_setCESAcceleratorData] appId : "+appId+" / FIND SERVER section!");
						isExistServerAccelerator = true;
						sectionData.appDatas = newAccDatasArr; // update
					}
				}
				
				var width = 250;
				var accTitle = "Recommended Apps";
				var accTitleSID = "TV_SID_EDEN_RECOMMENDED_APPS";
				if(contentId == "GAMES") {
					accTitle = "Recommended Games";
					accTitleSID = "TV_SID_GAMES_MSG_RECOMMENDED_GAMES";
				}else if(contentId == "BROWSER") {
					accTitle = "Recommended For You"; 
					accTitleSID = "TV_SID_EDEN_RECOMMENDED_FOR_YOU"; 
					width = Number(scene.width/scene.height * 250);
				}
				
				if(isExistServerAccelerator == false) { // not exist recommeded section -> need to create
					if(appData.accelerators == null) { // nothing
						appData.accelerators = [ new AcceleratorData(accTitle, newAccDatasArr, { w : width, h : 250 }, 'SERVER', accTitleSID) ];
					} else {
						appData.accelerators.push(new AcceleratorData(accTitle, newAccDatasArr, { w : width, h : 250 }, 'SERVER', accTitleSID));
					}
					Log.e("[EDEN] [appDataSync] [_setCESAcceleratorData] appId : "+appId+" / CREATE SERVER section!");
				}
				exports.localAppData.save();
				if(typeof(notifyCB) == 'function'){
					Log.d("[EDEN][DAO.js][appDataSync][_setCESAcceleratorData] appId : " + appId);
					notifyCB(appId);
				}
			}
		},
		_setCESData : function(accArray, code) {
			var CES_PATH = "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/ces/";
			if(code == "XA" || code == "XC") {
				accArray.push(new AppData({
					id : "111299000448", 
					name : "Quickflix", 
					appId : "111299000448", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"Quickflix/icon_167x94_20140806121317450.png",
					launcherFocusedIcon : CES_PATH+"Quickflix/icon_217x122_20140806121317450.png",
					acceleratorNormalIcon : CES_PATH+"Quickflix/icon_250x250_20140806121317450.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "111477000445", 
					name : "MUZIK", 
					appId : "111477000445", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"MUZIK/icon_167x94_20140806121317450.png",
					launcherFocusedIcon : CES_PATH+"MUZIK/icon_217x122_20140806121317450.png",
					acceleratorNormalIcon : CES_PATH+"MUZIK/icon_250x250_20140806121317450.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "3201511006472", 
					name : "Zing TV", 
					appId : "3201511006472", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"ZingTV/icon_167x94_20151120022642000.png",
					launcherFocusedIcon : CES_PATH+"ZingTV/icon_217x122_20151120022642000.png",
					acceleratorNormalIcon : CES_PATH+"ZingTV/icon_250x250_20151120022642000.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "111399002225", 
					name : "Bento Live", 
					appId : "111399002225", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"BentoLive/icon_167x94_20140806121317450.png",
					launcherFocusedIcon : CES_PATH+"BentoLive/icon_217x122_20140806121317450.png",
					acceleratorNormalIcon : CES_PATH+"BentoLive/icon_250x250_20140806121317450.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "111477000321", 
					name : "ch newsasia", 
					appId : "111477000321", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"ChannelNewsAsia/icon_167x94_20140806121317450.png",
					launcherFocusedIcon : CES_PATH+"ChannelNewsAsia/icon_217x122_20140806121317450.png",
					acceleratorNormalIcon : CES_PATH+"ChannelNewsAsia/icon_250x250_20140806121317450.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "3201510005851", 
					name : "Toon Goggles", 
					appId : "3201510005851", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"ToonGoggles/icon_167x94_20151229194830000.png",
					launcherFocusedIcon : CES_PATH+"ToonGoggles/icon_217x122_20151229194830000.png",
					acceleratorNormalIcon : CES_PATH+"ToonGoggles/icon_250x250_20151229194830000.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "11101314801", 
					name : "Putpat TV", 
					appId : "11101314801", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"Putpat/icon_167x94_20151012141733000.png",
					launcherFocusedIcon : CES_PATH+"Putpat/icon_217x122_20151012141733000.png",
					acceleratorNormalIcon : CES_PATH+"Putpat/icon_250x250_20151012141733000.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "111399001620", 
					name : "Net. TV", 
					appId : "111399001620", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"NET.TV/icon_167x94_20140806121317450.png",
					launcherFocusedIcon : CES_PATH+"NET.TV/icon_217x122_20140806121317450.png",
					acceleratorNormalIcon : CES_PATH+"NET.TV/icon_250x250_20140806121317450.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "3201506002906", 
					name : "Stan", 
					appId : "3201506002906", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"STAN/icon_167x94_20150810000924000.png",
					launcherFocusedIcon : CES_PATH+"STAN/icon_217x122_20150810000924000.png",
					acceleratorNormalIcon : CES_PATH+"STAN/icon_250x250_20150810000924000.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
			} else if(code == "XB") {
				accArray.push(new AppData({
					id : "11101265028", 
					name : "YuppTV", 
					appId : "11101265028", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"YuppTV/icon_167x94_20150302121317450.png",
					launcherFocusedIcon : CES_PATH+"YuppTV/icon_217x122_20150302121317450.png",
					acceleratorNormalIcon : CES_PATH+"YuppTV/icon_250x250_20150302121317450.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "11101000410", 
					name : "Vimeo", 
					appId : "11101000410", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"Vimeo/icon_167x94_20140806121317450.png",
					launcherFocusedIcon : CES_PATH+"Vimeo/icon_217x122_20140806121317450.png",
					acceleratorNormalIcon : CES_PATH+"Vimeo/icon_250x250_20140806121317450.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "3201508004948", 
					name : "Yahoo Screen", 
					appId : "3201508004948", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"Yahooscreen/icon_167x94_20151023180409000.png",
					launcherFocusedIcon : CES_PATH+"Yahooscreen/icon_217x122_20151023180409000.png",
					acceleratorNormalIcon : CES_PATH+"Yahooscreen/icon_250x250_20151023180409000.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "111199000451", 
					name : "AOL On", 
					appId : "111199000451", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"AOLOn/icon_167x94_20151203051416000.png",
					launcherFocusedIcon : CES_PATH+"AOLOn/icon_217x122_20151203051416000.png",
					acceleratorNormalIcon : CES_PATH+"AOLOn/icon_250x250_20151203051416000.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "3201504001846", 
					name : "Pluto.tv", 
					appId : "3201504001846", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"Pluto/icon_167x94_20150516011249000.png",
					launcherFocusedIcon : CES_PATH+"Pluto/icon_217x122_20150516011249000.png",
					acceleratorNormalIcon : CES_PATH+"Pluto/icon_250x250_20150516011249000.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "111399000741", 
					name : "The Weather Network", 
					appId : "111399000741", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"TheWeatherNetwork/icon_167x94_20151223015356000.png",
					launcherFocusedIcon : CES_PATH+"TheWeatherNetwork/icon_217x122_20151223015356000.png",
					acceleratorNormalIcon : CES_PATH+"TheWeatherNetwork/icon_250x250_20151223015356000.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "3201510005851", 
					name : "Toon Goggles", 
					appId : "3201510005851", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"ToonGoggles/icon_167x94_20151229194830000.png",
					launcherFocusedIcon : CES_PATH+"ToonGoggles/icon_217x122_20151229194830000.png",
					acceleratorNormalIcon : CES_PATH+"ToonGoggles/icon_250x250_20151229194830000.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "3201508004569", 
					name : "ATN News", 
					appId : "3201508004569", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"ATNNews/icon_167x94_20151008132516000.png",
					launcherFocusedIcon : CES_PATH+"ATNNews/icon_217x122_20151008132516000.png",
					acceleratorNormalIcon : CES_PATH+"ATNNews/icon_250x250_20151008132516000.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
				accArray.push(new AppData({
					id : "11101314801", 
					name : "Putpat TV", 
					appId : "11101314801", 
					appType : "web_app",
					launcherNormalIcon : CES_PATH+"Putpat/icon_167x94_20151012141733000.png",
					launcherFocusedIcon : CES_PATH+"Putpat/icon_217x122_20151012141733000.png",
					acceleratorNormalIcon : CES_PATH+"Putpat/icon_250x250_20151012141733000.png",
					launcherType : "launcher",
					action_play_url : null, 
					action_type : null
				}));
			}
			
			return accArray;
		}
	};// End property
})();

exports.ADMgr = (function() {
	var adagentBridge = null;
	var bridgeADAgent = null;
	var isExistADAtLauncher = false;
	var needUpdateADAcc = false;
	var needUpdateAppsADAcc = false;
	var adExecEnum = {
		AD_EXEC_REQUEST: 0,
		AD_EXEC_CLICK: 1,
		AD_EXEC_REPORT_IMPRESSION: 2,
		AD_EXEC_REPORT_HOVER: 3,
		AD_EXEC_REPORT_CLOSE: 4,
		AD_EXEC_IS_AVAILABLE: 5,
	};
	var adSID_US = "COM_SID_SPONSORED";
	var adSID_other = "COM_SID_AD";

	var requestADParam = "9037";  // default param  9037 = 9027 + game console 
	var autoVideoEnableFlag = true;
	var bIsYoutubeRuning = false;
	
	return {
		getADSID : function() {
			var currentCountry = Util.countryMgr.getCountryCode();
			if(currentCountry == "US") {
				return adSID_US;
			} else {
				return adSID_other;
			}
			return "";
		},
		getNeedUpdateAppsADAcc : function() {
			Log.d("[EDEN] [ADMgr] -------- <GET> getNeedUpdateAppsADAcc : "+needUpdateAppsADAcc);
			return needUpdateAppsADAcc;
		},
		setNeedUpdateAppsADAcc : function(val) {
			needUpdateAppsADAcc = val;
			Log.d("[EDEN] [ADMgr] -------- <SET> setNeedUpdateAppsADAcc : "+needUpdateAppsADAcc);
		},
		getNeedUpdateADAcc : function() {
			Log.d("[EDEN] [ADMgr] -------- <GET> getNeedUpdateADAcc : "+needUpdateADAcc);
			return needUpdateADAcc;
		},
		setNeedUpdateADAcc : function(val) {
			needUpdateADAcc = val;
			Log.d("[EDEN] [ADMgr] -------- <SET> setNeedUpdateADAcc : "+needUpdateADAcc);
		},
		getIsExistADAtLauncher : function() {
			// TODO check?
			return isExistADAtLauncher;
		},
		setIsExistADAtLauncher : function(val) {
			isExistADAtLauncher = val;
		},

		enableAutoVideoParam : function(){
		    Log.e("[DAO.js][ADCondition]enableAutoVideoParam >>>>");
			requestADParam = "9037"; // contain auto video 
		},
		
		initAsync : function() {
			if(adagentBridge == null) {
				adagentBridge = requireLibrary("ad-agent-bridge");
			}
			if(bridgeADAgent == null) {
				bridgeADAgent = new adagentBridge.ADAgentBridge();
				Log.e("[EDEN] [DAO.js] [ADMgr] createBridgeADAgent");
			}
		},

		getAutoVideoEnable : function(){
		
			return autoVideoEnableFlag;
		},


		isYoutubeRuning:function(){
			Log.e("[EDEN] [DAO.js] [bIsYoutubeRuning] " + bIsYoutubeRuning);		
			return bIsYoutubeRuning;
		},		

		checkIsYoutubeRuning: function( ){
			//return true;
			Log.e("[EDEN] [DAO.js] [checkIsYoutubeRuning] started !");							
	        var visiableAppList = ex.VDUtilBridge.getAppInfo();
	        if(visiableAppList == null || visiableAppList == '') {
	            // do nothing
	        } else if( typeof(visiableAppList) == 'object' || typeof(visiableAppList) == 'string') {
	            if(typeof(visiableAppList) == 'string') {
	                visiableAppList = visiableAppList.split(';');
	            }
	            for(var v = 0 in visiableAppList) {
	                var currentBackGroundAppId = visiableAppList[v];	               
	                Log.e("[EDEN] [DAO.js] [checkIsYoutubeRuning] currentBackGroundAppId: " + v  + " " + currentBackGroundAppId );
	                var wasAppInfo = voltapi.WAS.getAppInfo( currentBackGroundAppId );
	                if( wasAppInfo != -3 && wasAppInfo != -1 ){
		                Log.e("[EDEN] [DAO.js] [checkIsYoutubeRuning] wasAppInfo.app_id: " + wasAppInfo.app_id);
						//youtube live(3201707014489)
		                if( '3201707014489' === wasAppInfo.app_id ){							

							Log.e("[EDEN] [DAO.js] [checkIsYoutubeRuning] youtube is running !");							
							bIsYoutubeRuning = true;
							return true;
		                }
	               }
	            }
	        }

			Log.e("[EDEN] [DAO.js][checkIsYoutubeRuning] youtube is not running !");				
			bIsYoutubeRuning = false;
	        return false;			
	    },


		checkAutoVideoDisableCondition : function(appId){
			if (appId == "3201707014489"  ||  // youtube live
				appId == "111299001912"   ||   // youtube
				appId == "3201601007625"  ||  // hulu 
				appId == "111199000417"   ||   // HBO GO
				appId == "3201601007230"  ||  // HBO now
				appId == "3201601007492"  ||  // Yupp TV
				appId == "111012010001"   ||   // VUDU
				appId == "111299001510"   ||   // TWC
				appId == "3201608010239" ||  // TV plus VOD application
				appId == "3201512006963" ||  // Plex
				appId == "3201601007250" ||  // google play
				appId == "3201603008210" ||  // MLB
				appId == "3201506003227" ||
				appId == "3201511006673" ||  // STARZ
				appId == "3201704012161" ||
				appId == "3201702011808" ||  // cnn

				appId == "3201611010962" ||
				appId == "3201611010963" ||
				appId == "3201610010868" ||
				appId == "3201512006924" ||  // ShowTime
				
				appId == "3201606009840" ||
				appId == "3201605009473"  // NBC
				) {
				return true;
			}

			return false;
		},
		
		adCallback : function(cb) {
			Log.e("[EDEN] [DAO.js] [ADMgr] [adCallback] call adCallback function!");
			if(bridgeADAgent == null) {
				this.initAsync();
			}
			
			if(typeof(appList.getById('ads')) == "object" || appList.getById('ads') != undefined) {
				Log.e("[EDEN] [DAO.js] [ADMgr] @@@@@@@@@@@@@@@ before callback >> EXIST appList.getById('ads') !! RETURN !!!!!!! ----------- ");
				return;
			}

			autoVideoEnableFlag = true;

			if (requestADParam == "9037") {
				
				var visiableAppList = ex.VDUtilBridge.getAppInfo();
				if(visiableAppList == null || visiableAppList == '') {
					// do nothing
					Log.e("[EDEN] [DAO.js] [visiableApp] getappInfo  failed!!");
					if(visiableAppList == '')
					{
						Log.e("[EDEN] [DAO.js] [visiableApp] visiableAppList is empty");					
					}					
					
					autoVideoEnableFlag = false; // default case, if get the appInfo failed, just set the flag to false						
				} else if(typeof(visiableAppList) == 'object' || typeof(visiableAppList) == 'string') {
					if(typeof(visiableAppList) == 'string') {
						visiableAppList = visiableAppList.split(';');
					}

					//check visiable app list
					for(var v = 0 in visiableAppList) {
						var currentBackGroundAppId = visiableAppList[v];
						Log.e("[EDEN] [DAO.js] [visiableApp] [index:] " + v +" [currentBackGroundAppId:] " + currentBackGroundAppId);

					if(currentBackGroundAppId == "org.tizen.ignition" || currentBackGroundAppId == "org.tizen.netflix-app") { // these 2 apps do not need to get the ID from WAS

						Log.e("[EDEN] [DAO.js] [visiableApp] disable Auto Video@");
						autoVideoEnableFlag = false;
							break;
					} else {
						var wasAppInfo =  voltapi.WAS.getAppInfo(currentBackGroundAppId);
						if(wasAppInfo != -3 && wasAppInfo != -1) {
							Log.e("[EDEN] [DAO.js] [visiableApp] wasAppInfo.app_id: " + wasAppInfo.app_id);
							/*
							for(var index in wasAppInfo) {
								Log.e("[EDEN] [DAO.js] [visiableApp] wasAppInfo[ " + index + "] Value: " + wasAppInfo[index] + "  TYpe" + typeof(wasAppInfo[index]));
							}
							*/

							if (this.checkAutoVideoDisableCondition(wasAppInfo.app_id)) {
								Log.e("[EDEN] [DAO.js] [visiableApp] disable Auto Video@");
								autoVideoEnableFlag = false;
									break;
							}
						}
					}

					 }
				}

/*
				if (autoVideoFlag) {  // if it is false, do not need to check this condition
					var resVal = Vconf.getInteger("memory/video/resolution");
					Log.e("[EDEN] [DAO.js] [video/resolution] resVal: " + resVal);


					var resultLastService = Vconf.getString("memory/volt/last_service");

					Log.e("[EDEN] [DAO.js] [video/resolution] resultLastService: " + resultLastService);
					if (settingsFac.checkUHDVideoState(resVal) && resultLastService != "tv-service") {
						autoVideoFlag = false;
					}
				}	

				if (!autoVideoEnableFlag) {
					requestADParam = "9017";
				}
*/

			}

			Log.e("[EDEN] [DAO.js] [visiableApp] autoVideoEnableFlag " + autoVideoEnableFlag);
			
			var param_input = {
				param_exec_type: adExecEnum.AD_EXEC_REQUEST,
				param_reqs_cat:  "Featured",               // Firstscreen 카테고리 정보
				param_reqs_pid:  requestADParam,                   // 광고 placement ID
				param_reqs_appid: ex.VDUtilBridge.getLastVoltApp(), // background에서 돌고 있는 volt app ID
			};

			var callback = function(adEnum, pData) {
				Log.e("[EDEN] [DAO.js] [ADMgr] [adCallback] [callback] adEnum : "+adEnum+" / pData : "+pData);
				try{
					var data = JSON.parse(pData);
					Log.e("[EDEN] [DAO.js] [ADMgr] [adCallback] [ADAG_REQUEST_SUCESS] data : "+JSON.stringify(data));
				}catch(err) {
					Log.e("[EDEN] [DAO.js] [ADMgr] [adCallback] [ADAG_REQUEST_SUCESS] failt to parse data: " + err);
				}
				
				//////// FOR APPS accelarator
				try {
					if(typeof(cb) == 'function') {
						cb(data);
					}
				} catch(e) {
					Log.e("[EDEN] [DAO.js] [ADMgr] adCallback callback Error : "+e);
				}
			};
			 var adExecuteRet = bridgeADAgent.execute(JSON.stringify(param_input), callback);
			Log.e("[EDEN] [DAO.js] [ADMgr] [adCallback] [AD_EXEC_REQUEST] adExecuteRet : "+adExecuteRet);
		},
		clickAD : function(adid, clickid) {
			if(adid == undefined) { return; }
			clickid = Number(clickid);
			var param_input = { param_exec_type : adExecEnum.AD_EXEC_CLICK, param_click_id : clickid, param_reqs_adid: adid };
			Log.e("[EDEN] [DAO.js] [ADMgr] [clickAD] adid : "+adid+" / clickid : "+clickid+" / type : "+typeof(clickid));
			var adExecuteRet = bridgeADAgent.execute(JSON.stringify(param_input), function() {
				Log.e("[EDEN] [DAO.js] [ADMgr] [clickAD] adid : "+adid+" / clickid : "+clickid+" / adExecuteRet : "+adExecuteRet);
			});
			exports.launcherFocusMgr.setTopWindowHint(null);
		},
		impressionAD : function(adid, clickid) { // if AD tile is shown
			if(adid == undefined) { return; }
			clickid = Number(clickid);
			var param_input = { param_exec_type : adExecEnum.AD_EXEC_REPORT_IMPRESSION, param_click_id : clickid, param_reqs_adid: adid}; // TODO clickId
			Log.e("[EDEN] [DAO.js] [ADMgr] [impressionAD] adid : "+adid+" / clickid : "+clickid+" / type : "+typeof(clickid));
			var adExecuteRet = bridgeADAgent.execute(JSON.stringify(param_input), function() {
				Log.e("[EDEN] [DAO.js] [ADMgr] [impressionAD] adid : "+adid+" / clickid : "+clickid+" / adExecuteRet : "+adExecuteRet);
			});
		},
		reportCloseAD : function(adid, clickid) { // if AD tile is closed
			if(adid == undefined) { return; }
			clickid = Number(clickid);
			var param_input = {
					param_exec_type : adExecEnum.AD_EXEC_REPORT_CLOSE,
				    param_reqs_adid: adid,
					param_close_reason: 1,  //depends on the close situation
					param_smarthub_duration:  300, //smart hub show duration time. the unit is seconds.
					param_click_id : clickid // TODO clickId
			};
			Log.e("[EDEN] [DAO.js] [ADMgr] [reportCloseAD] adid : "+adid+" / clickid : "+clickid+" / type : "+typeof(clickid));
			var adExecuteRet = bridgeADAgent.execute(JSON.stringify(param_input), function() {
				Log.e("[EDEN] [DAO.js] [ADMgr] [reportCloseAD] adid : "+adid+" / clickid : "+clickid+" / adExecuteRet : "+adExecuteRet);
			});
		},

	};
}());

// utils.
function replaceImageUrl(url, type, isGame, isBrowser) {
	var current = Util.countryMgr.getCountryCode();
//	isGame = false; // 
//	Log.e("[EDEN] [appDataSync] current : "+current+" / isGame : "+isGame+" / isBrowser : "+isBrowser);
//	if(isGame == true) { // TODO remove///// temp code
//		var iconWidth = '342';
//		var iconHeight = '282';
//	} else
	if(isBrowser == true){
		var iconWidth = '444';
		var iconHeight = '250';
	}else {
		if(current == "X") { // if(current == "XA" || current == "XB" || current == "XC") {
			if(type == 1) { // focus
				var iconWidth = '217';
				var iconHeight = '122';
			} else if(type == 2) { // normal
				var iconWidth = '167';
				var iconHeight = '94';
			} else {
				var iconWidth = '250';
				var iconHeight = '250';
			}
		} else {
			if(type == 1) { // focus
				var iconWidth = '217';
				var iconHeight = '122';
			} else if(type == 2) { // normal
				var iconWidth = '167';
				var iconHeight = '94';
			} else {
				var iconWidth = '250';
				var iconHeight = '250';
			}
		}
	}

	try {
//		Log.e("[EDEN] [appDataSync] iconWidth : "+iconWidth+" / iconHeight : "+iconHeight+" / isGame : "+isGame);
		url = url.replace('{w}', iconWidth);
		url = url.replace('{h}', iconHeight);
		return url;
	} catch(e) {
		Log.e("[EDEN] [DAO.js] [appDataSync] replaceImageUrl >>> url : "+url+" / type : "+typeof(url)+" / e : "+e);
		return "";
	}
};

var replaceChar = function(origin, target, dest) {
	origin = String(origin);
	target = String(target);
	dest = String(dest);
	
	if(origin != null && origin != undefined && origin != ''
		&& target != null && target != undefined && target != ''
		&& dest != null && dest != undefined && dest != '') {
		Log.e("[REPLACE_CHAR] origin : "+origin+" / target : "+target+" / dest : "+dest);
		return origin.replace(target, dest);
	} else {
		Log.e("[REPLACE_CHAR] not available!");
		return String(false);
	}
};

exports.appsSyncMgr = (function() { // 앱싱크 관리
	var isDoingAppsSync = false; // 앱싱크 도중 여부
	var isCompletedAppsSync = false; // 앱싱크 완료 여부
	var _releaseCb = function() { };
	var _completeCb = function() { };
	
	return {
		getIsDoingAppsSync : function() {
			Log.e("[EDEN] [appsSyncMgr] [getIsDoingAppsSync] "+isDoingAppsSync);
			return isDoingAppsSync;
		},
		setIsDoingAppsSync : function(val) {
			isDoingAppsSync = val;
			Log.e("[EDEN] [appsSyncMgr] [setIsDoingAppsSync] "+isDoingAppsSync);
		},
		getIsCompletedAppsSync : function() {
			Log.e("[EDEN] [appsSyncMgr] [getIsCompletedAppsSync] "+isCompletedAppsSync);
			return isCompletedAppsSync;
		},
		setIsCompletedAppsSync : function(val) {
			isCompletedAppsSync = val;
			Log.e("[EDEN] [appsSyncMgr] [setIsCompletedAppsSync] "+isCompletedAppsSync);
		},
		_checkAppsSyncState : function(test) {
			if(voltapi.WAS.isOpened() == false) return false;
			
			var prefixLog = "";
			if(typeof(test) == "string") {
				prefixLog = test;
			}
			
			try {
				var syncSate = voltapi.WAS.getTVSyncState();
				Log.e("[EDEN] [appsSyncMgr] [############] "+prefixLog+" _checkAppsSyncState : "+syncSate);
				if(syncSate == 2) {  // AppsSync Complete
					Volt.setTimeout(function() {
						exports.PreloadAppMgr.save();
					}, 15000);
					return true;
				} else { // AppsSync Incomplete
					return false;
				}
			} catch(e) {
				Log.e("[EDEN] [appsSyncMgr] [_checkAppsSyncState] "+prefixLog+" _ON_JS_ERROR : "+e);
				return false;
			}
		},
		_appsSyncDownInstallFail : function(data1, eventName) {
			try {
				data1 = JSON.parse(data1);
				Log.d("[APPSYNC][" + data1.app_id + "] appsSyncDownInstallFail");
				this._releaseCb(data1.app_id);
			} catch(e) {
				Log.e("[EDEN] [DAO] ["+eventName+"] e : "+e);
			}
		},
		doAppsSync : function(setdimCb, setprogressCb, releaseCb, completeCb) {
			Log.e("[EDEN] [DAO] [appsSyncMgr] call doAppsSync !");
			if(voltapi.WAS.isOpened() == false) return;
			this.setIsCompletedAppsSync(false);
			if(this._checkAppsSyncState("[doAppsSync]") == true) {
				this.setIsDoingAppsSync(false); // end AppsSync!
				this.setIsCompletedAppsSync(true); // end success AppsSync!
				return; // 앱싱크 완료라면 재요청 금지 (WAS API)
			}
			if(this.getIsCompletedAppsSync() == true) {
				this.setIsDoingAppsSync(false); // end AppsSync!
				this.setIsCompletedAppsSync(true); // end success AppsSync!
				return; // 앱싱크 완료라면 재요청 금지 (Mgr 로컬)
			}
			if(this.getIsDoingAppsSync() == true) return; // 앱싱크 진행 중이면 재요청 금지
			
			setdimCb = setdimCb || function() { };
			setprogressCb = setprogressCb || function() { };
			releaseCb = releaseCb || function() { };
			completeCb = completeCb || function() { };
			
			this._releaseCb = releaseCb;
			this._completeCb = completeCb;
			
			var _this = this;
			var syncResult = voltapi.WAS.appsSync();
			Log.d("[EDEN] [APPSYNC][DAO][appsSyncMgr] [###] appssync result " + syncResult);
			
			if(syncResult == 0) { // success
				this.setIsDoingAppsSync(true); // start AppsSync!
				
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_APP_LIST_SYNC, function(eventType, appDataList, data2) {
					Log.d("[EDEN] [appsSyncMgr][###] WAS_APPS_SYNC event type:" + eventType);
					try{Log.e("[EDEN] [appsSyncMgr] WAS_APPS_SYNC data1 : " + appDataList);}catch(e){};
					
					if(appDataList != "null\n"){
						try {
							appDataList = JSON.parse(appDataList);
						} catch(e) {
							Log.e("[EDEN] [DAO] [appsSyncMgr] doAppsSync APPS_SYNC_LIST WAS_APPS_SYNC parse error.. e : "+e);
							return;
						}
						for(var i = 0; i < appDataList.length; i++){
							Log.d("[EDEN] [APPSYNC][DAO] [appsSyncMgr] [###] [APPS_SYNC_LIST] appDataList["+i+"].app_title : "+appDataList[i].app_title);
							if(appDataList[i].app_state == 1) { // temp///////////  && appDataList[i].app_featured == 2){	//install state
								var isContains = appList.containsByAppId(appDataList[i].app_id);
								Log.d("[EDEN] [APPSYNC][DAO] [appsSyncMgr] [###] [APPS_SYNC_LIST] appDataList["+i+"].app_title isContains? "+isContains);
								if(isContains){
									Log.d("[EDEN] [APPSYNC][DAO] [appsSyncMgr] [###] [APPS_SYNC_LIST] setdimCb !!!!!!!!!!!!!!! " + appDataList[i].app_title + " "  + appDataList[i].app_id);
									setdimCb(appDataList[i].app_id);
								}else{	
									Log.d("[EDEN] [APPSYNC][DAO] [appsSyncMgr] [###] [APPS_SYNC_LIST] new item............// ");
								};
							}
						}
					}
				});
				
				/////////////////////////////////////////////// add was event
				//download or download fail
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_DOWNLOAD_PROGRESS, function(eventType, data1, data2) {
//					Log.e("[WAS_EVENT_DOWNLOADING] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
					try {
						data1 = JSON.parse(data1);
						setprogressCb(data1.app_id, Number(data1.progress));
					} catch(e) {
						Log.d("[EDEN] [appsSyncMgr][DAO][WAS_EVENT_DOWNLOAD_PROGRESS] e : "+e);
					}
				});
				
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_DOWNLOAD_SUCCESS, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_DOWNLOAD_SUCCESS] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_DOWNLOAD_FAILED, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_DOWNLOAD_FAILED] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
					_this._appsSyncDownInstallFail(data1, "WAS_EVENT_DOWNLOAD_FAILED");
				});
				
				// installing
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_INSTALL_PROGRESS, function(eventType, data1, data2) {
//					Log.e("[WAS_EVENT_INSTALLING] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
					try {
						data1 = JSON.parse(data1);
						//setprogressCb(data1.app_id, Number(data1.progress)/2+50);
						Log.d("[EDEN] [appsSyncMgr] setprogressCb --------------------------------- " + data1.app_id + "/" + (Number(data1.progress)/2)+50);
					} catch(e) {
						Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_INSTALL_PROGRESS] e : "+e);
					}
				});
				
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_INSTALL_SUCCESS, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_INSTALL_SUCCESS] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
					var completeData = JSON.parse(data1);
					releaseCb(completeData.app_id);
					
					// for thumbnail failed tile.........
					try {
						var isNeedUpdatedThumbnail = exports.thumbnailMgr.needUpdateLocalThumbnail(completeData.app_id);
						Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_INSTALL_SUCCESS] isNeedUpdatedThumbnail : "+isNeedUpdatedThumbnail+" / completeData.app_id : "+completeData.app_id);
						if(isNeedUpdatedThumbnail == true) {
							exports.thumbnailMgr.updateLocalThumbnail(completeData.app_id);
						}
					} catch(e) {
						Log.e("[EDEN] [DADO.js] [appsSyncMgr] [WAS_EVENT_INSTALL_SUCCESS] [thumbnailMgr] ####### ON_JS_ERROR :"+e);
					}
				});
				
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_INSTALL_START, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_INSTALL_START] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_DOWNLOAD_CANCELED, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_DOWNLOAD_CANCELED] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_INSTALL_PLUGIN, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_INSTALL_PLUGIN] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_DOWNLOAD_PLUGIN_FAILED, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_DOWNLOAD_PLUGIN_FAILED] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_INSTALL_PLUGIN_SUCCESS, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_INSTALL_PLUGIN_SUCCESS] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_INSTALL_PLUGIN_FAILED, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_INSTALL_PLUGIN_FAILED] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				
				// uninstall
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_UNINSTALL_PROGRESS, function(eventType, data1, data2) {
					Log.e("[EDEN] [appsSyncMgr] [WAS_EVENT_UNINSTALL_PROGRESS] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_UNINSTALL_FAILED, function(eventType, data1, data2) {
					Log.e("[EDEN] [appsSyncMgr] [WAS_EVENT_UNINSTALL_FAILED] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_UNINSTALL_START, function(eventType, data1, data2) {
					Log.e("[EDEN] [appsSyncMgr] [WAS_EVENT_UNINSTALL_START] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_UNINSTALL_SUCCESS, function(eventType, data1, data2) {
					Log.e("[EDEN] [appsSyncMgr] [WAS_EVENT_UNINSTALL_SUCCESS] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				
				// appsync or appsync fail
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_APP_SYNC_COMPLETED, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_APP_SYNC_COMPLETED] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
					_this.setIsDoingAppsSync(false); // end AppsSync!
					_this.setIsCompletedAppsSync(true); // end success AppsSync!
					_this._checkAppsSyncState("[_checkAppsSyncState] [WAS_EVENT_APP_SYNC_COMPLETED] -------------"); // FOR TEST
					completeCb();
					exports.PXDBMgr.sendAppSyncDoneEvent();
				});
				
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_APP_SYNC_FAILED, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_APP_SYNC_FAILED] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
					_this.setIsDoingAppsSync(false); // end AppsSync!
					_this.setIsCompletedAppsSync(false); // end fail AppsSync!
					_this._checkAppsSyncState("[_checkAppsSyncState] [WAS_EVENT_APP_SYNC_FAILED] -------------"); // FOR TEST
					completeCb();
					exports.PXDBMgr.sendAppSyncDoneEvent();
				});
				
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_APP_SYNC_UNINSTALL_COMPLETED, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_APP_SYNC_UNINSTALL_COMPLETED] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				voltapi.WAS.addEventListener(voltapi.WAS.WAS_EVENT_APP_SYNC_INSTALL_COMPLETED, function(eventType, data1, data2) {
					Log.d("[EDEN] [appsSyncMgr][WAS_EVENT_APP_SYNC_INSTALL_COMPLETED] eventType : "+eventType+" / data1 : "+data1+" / data2 : "+data2);
				});
				
			} else {
				Log.e("[EDEN] [appsSyncMgr][DAO.js][AppsSyncMgr] fail appssync");
				this.setIsDoingAppsSync(false); // end AppsSync!
				this.setIsCompletedAppsSync(false); // end fail AppsSync!
				completeCb();
			}
		},
	};
})();

exports.PreloadAppMgr = new _PreloadAppMgr();
function _PreloadAppMgr(){
	this.preloadData = "";
	this.isPrelaunched = false;
	this.NUM_OF_PRELOADING = 7;
	this.getWAS = function(){
		var bridgeWAS = new (requireLibrary("voltwasbridge")).WASBridge();
		this.getWAS = function(){ return bridgeWAS; }
		return this.getWAS();
	};
	this.NUM_OF_PRELOADING = SystemInfo.getIntValue(SystemInfo.KEY_NUM_OF_PRELOADING) || 0;	//system cnt
	Log.e("[PreloadAppMgr] this.NUM_OF_PRELOADING " + this.NUM_OF_PRELOADING);
	
	this.prelaunch = function(cnt){
		var cnt = cnt || 0;
		var isLaunchPadReady = ex.VDUtilBridge.checkExistFile("/tmp/volt_process_pool_server");
		Log.e("[PreloadAppMgr] isLaunchPadReady : " + isLaunchPadReady);
		this.preloadData = Vconf.getString("db/eden/launcher/list");
		if(isLaunchPadReady && this.preloadData.length != 0){
			try{
				var list = this.preloadData.split("|");
				Log.e("[PreloadAppMgr] start " + list);
				var appCnt = 0;
				var launchCnt = 0;
				var isAgreeDisclaimer = Vconf.getInteger("db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree") == 0 ? false : true;
				for(var i = 0, max = list.length; i < max; i++, appCnt++, launchCnt++){
					var appId = list[i].split(";")[0];
					var isPreloading = list[i].split(";")[1];
					if(appId == "11101200001" || appId == "org.tizen.browser" || isPreloading == "false"){
						appCnt--;
					}
					if(appCnt < this.NUM_OF_PRELOADING) {
						if(appId == "111299001912"){ // yotube 
							var ddrMemorySize = SystemInfo.getIntValue(SystemInfo.KEY_DDR_MEMORY_SIZE);
							Log.e("[PreloadAppMgr] ddrMemorySize " + ddrMemorySize);
							if( !(1 > ddrMemorySize || 2 < ddrMemorySize) ){
								Log.e("[PreloadAppMgr] youtube default!! " + ddrMemorySize);
								launchCnt++;
							}
						}
						if(isAgreeDisclaimer == false && appId == "org.volt.apps"){
							continue;
						}
						if((appId == "org.volt.apps"  || appId == "org.volt.games" || appId == "3201512006785" )){ // 3201512006785 == amazon
							Volt.setTimeout(
								function(app_id){
									if(app_id == "3201512006785"){
										app_id = 'org.tizen.ignition';
									}
									return function(){
										var is_lack_of_memory = Vconf.getBool("memory/preloading/lack_of_memory");
										Log.e("[PreloadAppMgr] try preloading: " + app_id ); 
										if(is_lack_of_memory == false){
											Log.e("[PreloadAppMgr] launch " + app_id);
											var aul = new (ex.Aul.getInstance())();
											var ret = aul.launchAppAsync(app_id, {"preloading": "true", "noRaiseXWindow" : "true"});
											Log.e("[PreloadAppMgr] success preloading : " + app_id );
										}else{
											Log.e("[PreloadAppMgr] failed preloading : " + app_id + " / Out of RAM memory"); 
										}
									};
							}(appId), 10000 * launchCnt);
						}
					}	
				}
				this.prelaunch = function(){};
			}catch(e){
				Log.e("[PreloadAppMgr] prelaunch err :" + e);
			}
		}else if(cnt < 10){
			var that = this;
			Volt.setTimeout(function() {
				that.prelaunch(cnt + 1);
			}, 5000);
		}
	};

	this.save = function(data, isRetry){
		Log.e("[PreloadAppMgr] save");
		var isWasReady = ex.VDUtilBridge.checkExistFile("/tmp/was_ready");
		var isRetry = isRetry || 0
		Log.e("[PreloadAppMgr] isWasReady : " + isWasReady);
		if(isWasReady){
			try{//this.NUM_OF_PRELOADING
				this.preloadData = "";
				var launchFlag = false;
				for (var i = 3, max = appList.size(); i < max; i++) {	// 3 = system cnt
					var appData = appList.get(i);
					if(appData.appType == "web_app" || String(appData.appId).split("org.volt.").length == 2){
						var isMultitaskingSupport = false;
						if(appData.appType == "web_app"){
 								try{
									if(voltapi.WAS.isOpened() == true) {
										var wasAppInfo = voltapi.WAS.getAppInfo(appData.appId);
										Log.d("[PreloadAppMgr] -------------------------------------------------- " + appData.appId+" / wasAppInfo : "+wasAppInfo + " / tizen_id : " + wasAppInfo.app_tizen_id + " / " + wasAppInfo.app_type);
										if( wasAppInfo.app_type != 16)	{										
											if(wasAppInfo != -1 && wasAppInfo != -3) {
												isMultitaskingSupport = this.getWAS().GetMetadataKey("http://samsung.com/tv/metadata/prelaunch.support", appData.appId);
											}
											if(isMultitaskingSupport == "" && wasAppInfo.app_type == 2){
												isMultitaskingSupport  = "true";
											}else if(isMultitaskingSupport == "false"){
												isMultitaskingSupport  = "false";
											}else{
												isMultitaskingSupport  = "true";
											}
										}
										else{
											Log.e("[EDEN][preloadingMgr] This is Gameapp ,set isMultitasking false");
										}
									}
								}catch(e){};
							}
					
						if(appData.appId == "org.volt.apps" || appData.appId == "org.volt.games"){
							isMultitaskingSupport = "true";
						}
						this.preloadData += (appData.appId + ";" + (isMultitaskingSupport == "true" ? "true" : "false") + "|");
					}
				}
				this.preloadData = this.preloadData.substring(0, this.preloadData.length-1);
				Log.e("[PreloadAppMgr] -------------------------------------------------- save complete: " + this.preloadData );
				Vconf.setString("db/eden/launcher/list", this.preloadData);
			}catch(e){
				Log.e("[PreloadAppMgr] err " + e);
			}
		}else if(isRetry < 3){
			var that = this;
			Volt.setTimeout(function() {
				that.save(data, isRetry + 1);
			}, 10000);
		}
	};
};

exports.networkMgr = (function() {
	var bridgeNetwork = null;
	var isFirstChanged = false;
	var isSetChangedCallback = false;
	
	return {
		createBridge : function() {
			Log.d("[EDEN] [networkMgr] createBridge !");
			if(bridgeNetwork == null){
				var networkBridge = requireLibrary("voltnetworkbridge");
				bridgeNetwork = new networkBridge.NetworkBridge();
			}
		},
		isConnected : function() {
			if(bridgeNetwork == null){
				var networkBridge = requireLibrary("voltnetworkbridge");
				bridgeNetwork = new networkBridge.NetworkBridge();
			}
			var result = bridgeNetwork.IsNetworkConnected();
			Log.d("[EDEN] [networkMgr] isConnected ? "+((result == 1) ? true : false)+" / result : "+result);
			return (result == 1) ? true : false;
		},
		setChangedCallback : function(cb) {
			isSetChangedCallback = true;
			Log.d("[EDEN] [networkMgr] setChangedCallback cb : "+typeof(cb));
			bridgeNetwork.onNetworkCallback = function(data){
				Log.d("[EDEN] [networkMgr] onNetworkCallback ? "+JSON.stringify(data));
				if(typeof(cb) == "function") {
					cb(data);
				}
			};
		},
		setIsFirstChanged : function(val) {
			isFirstChanged = val;
		},
		getIsFirstChanged : function() {
			return isFirstChanged;
		},
		isNullBridgeNetwork : function() {
			return (bridgeNetwork == null) ? true : false;
		},
		getIsSetChangedCallback : function() {
			return isSetChangedCallback;
		},
	};
}());

exports.helpTextMgr = (function() {
	var helpTextAccMap = {};
	var helpTextScriptMap = { // TODO
		network : "TV_SID_EDEN_NOT_CONNECTED_INTERNET_FEATURE_INTERNET", //"You are not connected to the Internet. This feature requires an Internet connection.",
		disclaimer : "COM_SID_AGREE_TERMS_AND_POLICY_FEATURE_SELECT_BUTTON",
		noaccelerator : "TV_SID_EDEN_MIX_RUN", // Run <<A>>.
		noaccelerator_partnership : "The TV is not connected to the network.", // TODO
		liveTv_checkCable : 'TV_SID_EDEN_LIVE_TV_NOT_AVAIL_CHECK_CABLE',
		liveTv_checkConnection : 'TV_SID_EDEN_LIVE_TV_NOT_AVAIL_CHECK_CONNECTION',
		source_noAccelerator : 'TV_SID_EDEN_MIX_SWITCH_TO',
		usb_disconnected : 'TV_SID_EDEN_SOTRAGE_DEVICE_DISCONNECTED',
		search_default : 'TV_SID_SEARCH_FOR_TV_PROGRAM_TV_CHANNEL_APPLICATION',
		search_default_others : 'TV_SID_SEARCH_FOR_CONTENT_BY_KEYWORD'
	};
	var HELPTEXT_TEXT_ACC_WIDTH = scene.width;
	var HELPTEXT_TEXT_ACC_HEIGHT = scene.height * 0.302777;
	var removeHelpTextAcceleratorFunc = null;
	var samsungServiceAppIdArr = ["org.volt.apps", "org.volt.games", "org.tizen.browser"];
//	var isShowingJSHelpText = false;
//	var checkConditionUpdateHelpTextFunc = null;
	
	return {
		setIsShowingJSHelpText : function(val) {
//			isShowingJSHelpText = val;
//			Log.e("[EDEN] [DAO.js] [helpTextMgr] [setIsShowingJSHelpText] <<SET>> isShowingJSHelpText : "+val);
		},
		getIsShowingJSHelpText : function() {
//			Log.e("[EDEN] [DAO.js] [helpTextMgr] [getIsShowingJSHelpText] <<GET>> isShowingJSHelpText : "+isShowingJSHelpText);
//			return isShowingJSHelpText;
		},
		getHelpTextAcceleratorLayout : function() {
			var obj = {
					width : HELPTEXT_TEXT_ACC_WIDTH,
					height : HELPTEXT_TEXT_ACC_HEIGHT,
			}
			return obj;
		},
		getHelpTextShowingCondition : function(appId) {
			var resultObj = {
					result : false,
					type : "",
			};
			
			var isContainsApp = appList.containsByAppId(appId);
			if(isContainsApp == false) {
				var resultObj = {
						result : false,
						type : "",
				};
				Log.e("[EDEN] [DAO.js] [helpTextMgr] isContainsApp !!!!!! appId : "+appId+" / getHelpTextShowingCondition : "+JSON.stringify(resultObj)+" / type : "+typeof(resultObj));
				return resultObj;
			}
			
			var targetAppData = appList.getByAppId(appId);
			
			// check settings, source, ad, liveTV
			var isSettings = (appId == "org.tizen.menu");
			var isSource = (appId == "source");
			var isAds = (targetAppData.launcherType == "ads");
			var isLive = (appId == "livetv" || appId == "livetv_add" || appId == "livetv_stb"); // TODO check
			if(isSettings == true || isAds == true || isLive == true || isSource === true) {
				Log.e("[EDEN] [DAO.js] [helpTextMgr] appId : "+appId+" / getHelpTextShowingCondition : "+JSON.stringify(resultObj)+" / type : "+typeof(resultObj));
				return resultObj;
			}
			
			// source launcher for displaying disconnected usb message
			var isAddedFromSource = (appId.indexOf("SOURCE") >= 0 && appId.indexOf("LAUNCHER") >= 0);
			Log.e("[EDEN] [DAO.js] [helpTextMgr] sourceLauncher, isAddedFromSource: " + isAddedFromSource + "/ appId : "+appId+" / targetAppData.state : "+targetAppData.state);
			if(isAddedFromSource === true) {
				Log.e("[EDEN] [DAO.js] [helpTextMgr] [getHelpTextShowingCondition] sourceLauncher, " + appId + "/ " + targetAppData.sourceTypeNum  + "/ " + targetAppData.sourceState);
				var isUSB = (targetAppData.sourceTypeNum === ex.SourceBridge.SOURCE_USB || targetAppData.sourceTypeNum === ex.SourceBridge.SOURCE_PVR)? true : false;
				if(isUSB === true && targetAppData.sourceState === "DEACTIVATED") {
					resultObj.result = true;
					resultObj.type = "usb_disconnected";
				}
				return resultObj;
			}
			/*
			//TODO :: Need to Check with getSourceState vlaue
			if(isLive == true)
			{
				var retSourceStateObj =  ex.SourceBridge.getSourceState();						
				if(retSourceStateObj.ret == true && retSourceStateObj.sourceState == ex.SourceBridge.SOURCE_STATE_NO_SIGNAL){
					resultObj.result = true;
					resultObj.type = 'liveTv_checkCable';				
					return resultObj;
				}

				var retServiceCountObj =  ex.SourceBridge.getServiceCount();			
				if(retServiceCountObj.ret == true && retServiceCountObj.nChannelCount == 0){
					resultObj.result = true;
					resultObj.type = 'liveTv_checkConnection';				
					return resultObj;
				}
				
				return resultObj;
			}
			*/
			
			var hasAcc = targetAppData.hasAccelerators();
			Log.e("[EDEN] [DAO.js] [helpTextMgr] appId : "+appId+" / hasAcc : "+hasAcc);
			
			// check OOBE infomation
			var OOBEInfo = {
				isConnectedNetwork : exports.networkMgr.isConnected(),
				isAgreedDisclaimer : (Vconf.getInteger("db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree") === 0 ? false : true),
				//isAgreedRevisedDisclaimer : (Vconf.getInteger("db/homedatacontrol/disclaimer_revised") === 1? true : false),
				isStoreMode : exports.storeModeMgr.getIsStoreMode(),
				isCISBlock : (Vconf.getInteger("db/comss/cisblock") === 2 ? true : false)
			};
			if(OOBEInfo.isStoreMode == true && appId == "org.volt.apps") {
				resultObj.result = false;
				resultObj.type = '';
				Log.e("[EDEN] [DAO.js] [helpTextMgr] [storeModeMgr] FOR storeMode exception !");
				return resultObj;
			} else if((OOBEInfo.isAgreedDisclaimer == false /*|| OOBEInfo.isAgreedRevisedDisclaimer == true*/) && OOBEInfo.isCISBlock == false) {
				resultObj.result = true;
				resultObj.type = 'disclaimer';
				Log.e("[EDEN] [DAO.js] [helpTextMgr] appId : "+appId+" / getHelpTextShowingCondition : "+JSON.stringify(resultObj)+" / type : "+typeof(resultObj));
				return resultObj;
			} else if(OOBEInfo.isConnectedNetwork == false && hasAcc == false) {
				resultObj.result = true;
				resultObj.type = 'network';
				Log.e("[EDEN] [DAO.js] [helpTextMgr] appId : "+appId+" / getHelpTextShowingCondition : "+JSON.stringify(resultObj)+" / type : "+typeof(resultObj));
				return resultObj;
			}
			
			// check web_app + hasAccelerator
			//Log.e("[EDEN] [DAO.js] [helpTextMgr] ############# hasAcc :"+hasAcc+" / length : "+targetAppData.accelerators+" /type : "+typeof(targetAppData.accelerators));
			if(targetAppData.appId == "org.volt.search-all" && targetAppData.accelerators == undefined){
				resultObj.result = true;

				var tempCountryCode = Util.countryMgr.getCountryCode();
				Log.e("[EDEN][SEARH]  CountryCode For HelpText: " + tempCountryCode);
					
					if(tempCountryCode == 'US'){
						resultObj.type = 'search_default';
						Log.e("[EDEN][SEARH]  US Default HelpText: ");
					}
					else {
						resultObj.type='search_default_others';	
					}

				Log.e("[EDEN] [DAO.js] [helpTextMgr] appId : "+appId+" / search_default !!!!!!! / getHelpTextShowingCondition : "+JSON.stringify(resultObj));
				return resultObj;
			}else if((targetAppData.appType == "web_app" || targetAppData.appType == "game_app") && OOBEInfo.isConnectedNetwork == true && targetAppData.hasAccelerators() == false && targetAppData.isPartnership == false) {
				// TODO check partnership
				resultObj.result = false; //true; //TODO
				resultObj.type = 'noaccelerator';
				Log.e("[EDEN] [DAO.js] [helpTextMgr] appId : "+appId+" / isPartnership : false / getHelpTextShowingCondition : "+JSON.stringify(resultObj)+" / type : "+typeof(resultObj));
				return resultObj;
			} else if(OOBEInfo.isConnectedNetwork == true && (targetAppData.appType == "web_app" || targetAppData.appType == "game_app") && targetAppData.hasAccelerators() == false && targetAppData.isPartnership == true) {
				// TODO check partnership
				resultObj.result = false; //true; //TODO
				resultObj.type = 'noaccelerator_partnership';
				Log.e("[EDEN] [DAO.js] [helpTextMgr] appId : "+appId+" / isPartnership : true / getHelpTextShowingCondition : "+JSON.stringify(resultObj)+" / type : "+typeof(resultObj));
				return resultObj;
			}
			
			Log.e("[EDEN] [DAO.js] [helpTextMgr] appId : "+appId+" / isPartnership : true / getHelpTextShowingCondition : "+JSON.stringify(resultObj)+" / type : "+typeof(resultObj));
			return resultObj;
		},
		getHelpTextScript : function(type) {
			return helpTextScriptMap[type];
		},
		getHelpTextDummyAccelerator : function(launcherAppId, helpTextType) {
			// TODO text Accelerator : NATIVE !!!
			var helpTextMsg = this.getHelpTextMsg(launcherAppId, helpTextType);
			var script = helpTextMsg.script;
			var sid = helpTextMsg.sid;
			
			var helpTextAcc = new AppData({
				id : 'EdenHelpText_'+launcherAppId,
				name : 'EdenHelpText_'+launcherAppId, 
				appId : 'EdenHelpText_'+launcherAppId, 
				appType : 'help_text',
				accelerators : null,
				icon : '', 
				downIcon : '', 
				launcherNormalIcon : '', 
				launcherFocusedIcon : '', 
				acceleratorNormalIcon : '',
				launcherType : 'help_text',
				title : script,
				titleSID : sid,
			});
			var helpTextSection = new AcceleratorData(' ', [ helpTextAcc ], { w : HELPTEXT_TEXT_ACC_WIDTH, h : HELPTEXT_TEXT_ACC_HEIGHT}, "HELPTEXT");
			return helpTextSection;
		},
		pushHelpTextAreaMap : function(appId, helpTextType) {
			if(helpTextAccMap[appId]) {
				Log.e("[EDEN] [DAO.js] [helpTextMgr] [pushHelpTextAreaMap] [before] exist, appId : "+appId+" / exist : "+helpTextAccMap[appId].type);
			}else{
				Log.e("[EDEN] [DAO.js] [helpTextMgr] [pushHelpTextAreaMap] [before] not exist appId : "+appId+" / exist : "+helpTextAccMap[appId]);
			}
			helpTextAccMap[appId] = { isExist : true, type : helpTextType };
			Log.e("[EDEN] [DAO.js] [helpTextMgr] [pushHelpTextAreaMap] [after] appId : "+appId+" / type : "+helpTextAccMap[appId].type);
		},
		popHelpTextAreaMap : function(appId) {
			delete helpTextAccMap[appId];
			Log.e("[EDEN] [DAO.js] [helpTextMgr] [popHelpTextAreaMap] appId : "+appId+" / val : "+helpTextAccMap[appId]);
		},
		getIsExistHelpTextAcc : function(appId) {
			var isExistHelpTextAcc = false;
			if(helpTextAccMap[appId] && helpTextAccMap[appId].isExist == true) {
				isExistHelpTextAcc = true;
				Log.e("[EDEN] [DAO.js] [helpTextMgr] [getIsExistHelpTextAcc] appId : "+appId+" / isExistHelpTextAcc : "+isExistHelpTextAcc);
			} else {
				isExistHelpTextAcc = false;
			}
			return isExistHelpTextAcc;
		},
		getHelpTextAccMap : function(appId) {
			if(helpTextAccMap[appId]) {
				return helpTextAccMap[appId];
			} else {
				return false;
			}
		},
		setRemoveHelpTextAcceleratorFunc : function(func) {
			if(typeof(func) == "function") {
				removeHelpTextAcceleratorFunc = func;
			}
		},
		removeHelpTextAccCreateOriginalAcc : function(app, isIncludeSamsungService, isOnlyRemove) {
			Log.e("[EDEN] [DAO.js] [helpTextMgr] [removeHelpTextAccCreateOriginalAcc] isIncludeSamsungService : "+isIncludeSamsungService);
			if(app) {
				var appId = app.appId;
				Log.e("[EDEN] [DAO.js] [helpTextMgr] [removeHelpTextAccCreateOriginalAcc] appId : "+appId+" / val : "+helpTextAccMap[appId]+" / isIncludeSamsungService : "+isIncludeSamsungService+" / this.getIsExistHelpTextAcc(appId) : "+this.getIsExistHelpTextAcc(appId));
				if(this.getIsExistHelpTextAcc(appId) == true) {
					var isHelpTextResult = false;
					if(typeof(removeHelpTextAcceleratorFunc) == "function") {
						isHelpTextResult = removeHelpTextAcceleratorFunc(app, isOnlyRemove);
					}
					Log.e("[EDEN] [DAO.js] [helpTextMgr] [removeHelpTextAccCreateOriginalAcc] isHelpTextResult : "+isHelpTextResult);
					if(isHelpTextResult == false) {
						this.popHelpTextAreaMap(appId);
						Log.e("[EDEN] [DAO.js] [helpTextMgr] [removeHelpTextAccCreateOriginalAcc] getIsExistHelpTextAcc TRUE !! / AFTER >> val : "+helpTextAccMap[appId]);
					}
				}
			}
			if(isIncludeSamsungService == true) { // using changedCallback firstChangeTime...
				for(var i = 0; i < samsungServiceAppIdArr.length; i++) {
					if(panelSupportMgr.getSupportVal(samsungServiceAppIdArr[i])) {
						this.removeHelpTextAccCreateOriginalAcc(appList.getByAppId(samsungServiceAppIdArr[i]));
					}
				}
			}
		},
		getHelpTextMsg : function(_appId, _type) {
			var result = {
				script: "",
				sid: ""
			};
			var script = "";
			
			result.sid = helpTextScriptMap[_type];
			script = SIDMgr.getSIDText(result.sid) || "";
			if(script.indexOf("<<A>>") != -1) {
				// Get app name for replacing
				var appName = "";
				var appData = appList.getByAppId(_appId);
				appName = appData.name;
				
				Log.d("[EDEN][DAO][getHelpTextMsg][helpTextMgr] _appId: " + _appId + "/ name: " + appName);
				try {
					result.script = script.replace("<<A>>", appName);
				} catch(e) {
					Log.e("[EDEN][DAO][getHelpTextMsg][helpTextMgr][ERROR] fail to replace <<A>> : " + e);
				}
				result.sid = "";
			}else {
				result.script = script;
			}
			return result;
		},
		replaceHelpTextScript : function(script, appName) {
			var result = "";
			try {
				result = script.replace("<<A>>", appName);
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [helpTextMgr] [replaceHelpTextScript] replace ERROR : "+e);
			}
			return result;
		},
		changeLanguageHelpTextAcc : function() {
			for(var i in helpTextAccMap) {
				var type = helpTextAccMap[i].type;
				Log.d("[EDEN] [helpTextMgr] ~~~~~~~~~~~~~helpTextAccMap["+i+"].type : "+type);
				if(type == "noaccelerator") {
					var nativeAccId = "EdenHelpText_"+i;
					var listIdx = appList.getNativeLauncherListIndex();
					var itemIdx = appList.getNativeLauncherItemIndex(listIdx, i);
					
					var sid = this.getHelpTextScript(type);
					var script = SIDMgr.getSIDText(sid) || "";
					
					 script = this.replaceHelpTextScript(script, appList.getByAppId(i).name);
					
					Log.d("[EDEN] [helpTextMgr] ~~~~~~~~~~~~~nativeAccId : "+nativeAccId+" / listIdx : "+listIdx+" / itemIdx : "+itemIdx+" / sid : "+sid+" / script : "+script);
//					exports.edenListWidget.setTextAcceleratorItemWithSid(nativeAccId, listIdx, itemIdx, "title", script, sid);
				}
			}
		},
	};
}());

exports.setupTileMgr = (function() {
	return {
		getViewingSetupAccelerator : function(launcherAppId) {
			var BASE_PATH = "/usr/apps/org.volt.firstscreen/bin/src_original/";
			var acceleratorArr = [new AppData('0', '', 'EdenViewingTile_'+launcherAppId, 'wizard', null, BASE_PATH + 'resource/setup.png', BASE_PATH + 'resource/setup.png', 'launcher')];
			var viewingSection = new AcceleratorData(' ', acceleratorArr, { w : 250, h : 250}, "VIEWING");
			return viewingSection;
		},
	};
}());

exports.instantOnMgr = (function() {
	var resultAutoStart = Vconf.getInteger("db/menu/smart_hub/ontvsetting/auto_start");
	var resultDefaultDisclaimeragree = Vconf.getInteger("db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree");
	var resultLastService = Vconf.getString("memory/volt/last_service");
	var isRiseEdenAfterInstantOn = false;
	var isRiseEdenAfterWakeUp = false;
	var isReceivedWakeUp = false;
	
	return {
		getIsReceivedWakeUp : function() {
			Log.d("[EDEN] [instantOnMgr] [getIsReceivedWakeUp] <GET> isReceivedWakeUp : "+isReceivedWakeUp);
			return isReceivedWakeUp;
		},
		setIsReceivedWakeUp : function(val, cb) {
			isReceivedWakeUp = val;
			Log.d("[EDEN] [instantOnMgr] [setIsReceivedWakeUp] <SET> isReceivedWakeUp : "+isReceivedWakeUp);
			if(typeof(cb) == "function") {
				Log.d("[EDEN] [instantOnMgr] [setIsReceivedWakeUp] <SET> DO callbackFunc ! --- ");
				cb();
			}
		},
		getRiseFlag : function() {
			this._updateVconfValue(true);
			Log.e("[EDEN] [instantOnMgr] [getRiseFlag] resultAutoStart : "+resultAutoStart+" / resultDefaultDisclaimeragree : "+resultDefaultDisclaimeragree+" / resultLastService : "+resultLastService);

			if(resultLastService == "app-source") {
				if(resultAutoStart == 0 || resultDefaultDisclaimeragree == 0) {
					isRiseEdenAfterWakeUp = false; // For LateWakeUp
				} else {
					isRiseEdenAfterWakeUp = true; // For LateWakeUp
				}
				Log.e("[EDEN] [instantOnMgr] [getRiseFlag] resultLastService : "+resultLastService+" >>> isRiseEdenAfterWakeUp : "+isRiseEdenAfterWakeUp);
				isRiseEdenAfterInstantOn = false;
				return isRiseEdenAfterInstantOn;
			} else if(resultAutoStart == 0 || resultDefaultDisclaimeragree == 0) { // no rise in advance
				isRiseEdenAfterInstantOn = false;
				return isRiseEdenAfterInstantOn;
			} else {
				isRiseEdenAfterInstantOn = true;
				return isRiseEdenAfterInstantOn;
			}
		},
		getRiseFlagForWakeUp : function() {
			Log.e("[EDEN] [instantOnMgr] [getRiseFlagForWakeUp] isRiseEdenAfterWakeUp : "+isRiseEdenAfterWakeUp);
			return isRiseEdenAfterWakeUp;
		},
		getRiseFlagNoCheckLastService : function() {
			this._updateVconfValue(false);
			Log.e("[EDEN] [instantOnMgr] [getRiseFlagNoCheckLastService] resultAutoStart : "+resultAutoStart+" / resultDefaultDisclaimeragree : "+resultDefaultDisclaimeragree);
			if(resultAutoStart == 0 || resultDefaultDisclaimeragree == 0) { // no rise in advance
				isRiseEdenAfterInstantOn = false;
				return isRiseEdenAfterInstantOn;
			} else {
				isRiseEdenAfterInstantOn = true;
				return isRiseEdenAfterInstantOn;
			}
		},
		_updateVconfValue : function(isResetRiseEdenAfterWakeUpVal) {
			if(isResetRiseEdenAfterWakeUpVal) {
				isRiseEdenAfterWakeUp = false; // For WakeUp
				Log.e("[EDEN] [instantOnMgr] [_updateVconfValue] RESET >> isResetRiseEdenAfterWakeUpVal : "+isResetRiseEdenAfterWakeUpVal+" / isRiseEdenAfterWakeUp : "+isRiseEdenAfterWakeUp);
			}
			resultAutoStart = Vconf.getInteger("db/menu/smart_hub/ontvsetting/auto_start");
			resultDefaultDisclaimeragree = Vconf.getInteger("db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree");
			resultLastService = Vconf.getString("memory/volt/last_service");
		},
	};
}());

exports.bgAnimMgr = (function() {
	var startBgAnimF = null;
	var stopBgAnimF = null;
	var stopTilelineF = null;
	var startTilelineF = null;
	var startBgAnimOnColdBootTime = false;
	var isDoingToggleAnim = false;
	var toggleAnimTimer = null;
	
	return {
		setStartBgAnim : function(bgFunction) {
			if(typeof(bgFunction) == "function") {
				startBgAnimF = bgFunction
			}
		},
		setStopBgAnim : function(bgFunction) {
			if(typeof(bgFunction) == "function") {
				stopBgAnimF = bgFunction
			}
		},
		setStartTimeline : function(bgFunction) {
			if(typeof(bgFunction) == "function") {
				startTilelineF = bgFunction
			}
		},
		setStopTimeline : function(bgFunction) {
			if(typeof(bgFunction) == "function") {
				stopTilelineF = bgFunction
			}
		},
		doStartBgAnim : function(bgFunction) {
			Log.d("[EDEN] [bgAnimMgr] typeof(startBgAnimF) : "+typeof(startBgAnimF));
			if(typeof(startBgAnimF) == "function") {
				startBgAnimF();
			}
		},
		doStopBgAnim : function(bgFunction) {
			Log.d("[EDEN] [bgAnimMgr] typeof(stopBgAnimF) : "+typeof(startBgAnimF));
			if(typeof(stopBgAnimF) == "function") {
				stopBgAnimF();
			}
		},
		doStartTimeline: function(bgFunction) {
			Log.d("[EDEN] [bgAnimMgr] typeof(startTilelineF) : "+typeof(startTilelineF));
			if(typeof(startTilelineF) == "function") {
				startTilelineF();
			}
		},
		doStopTimeline: function(bgFunction) {
			Log.d("[EDEN] [bgAnimMgr] typeof(stopTilelineF) : "+typeof(stopTilelineF));
			if(typeof(stopTilelineF) == "function") {
				stopTilelineF();
			}
		},
		setStartBgAnimOnColdBootTime: function(val) {
			startBgAnimOnColdBootTime = val;
			Log.d("[EDEN] [bgAnimMgr] setStartBgAnimOnColdBootTime : "+startBgAnimOnColdBootTime);
		},
		getStartBgAnimOnColdBootTime: function() {
			return startBgAnimOnColdBootTime;
			Log.d("[EDEN] [bgAnimMgr] getStartBgAnimOnColdBootTime : "+startBgAnimOnColdBootTime);
		},
		setIsDoingToggleAnim: function(val) {
			isDoingToggleAnim = val;
			Log.d("[EDEN] [bgAnimMgr] <set> setIsDoingToggleAnim  : "+isDoingToggleAnim);
			if(isDoingToggleAnim == true) {
				if(toggleAnimTimer !== null) {
					Log.d("[EDEN] [bgAnimMgr] toggleAnimTimer clearTimeout !!!!!!!! "+toggleAnimTimer);
					Volt.clearTimeout(toggleAnimTimer);
				}
				toggleAnimTimer = Volt.setTimeout(function() {
					if(isDoingToggleAnim == true) {
						isDoingToggleAnim = false;
						Log.d("[EDEN] [bgAnimMgr] reset isDoingToggleAnim = false after 3s");
					}
				}, 3000);
			}
		},
		getIsDoingToggleAnim: function() {
			Log.d("[EDEN] [bgAnimMgr] <get> getIsDoingToggleAnim  : "+isDoingToggleAnim);
			return isDoingToggleAnim;
		},
	};
}());

exports.onResumeMgr = (function() {
	var isLaunchOnResumeApp = false;
	var isFallEdenUI = false;
	var isLaunchingWebApp = false;
	var isIgnoreLowerWindow = false;
	
	return {
		setIgnoreLowerWindow : function(val) {
			Log.e("[EDEN] [onResumeMgr] [setIgnoreLowerWindow] isIgnoreLowerWindow : "+val);
			isIgnoreLowerWindow = val;
		},
		getIgnoreLowerWindow : function() {
			Log.e("[EDEN] [onResumeMgr] [getIgnoreLowerWindow] isIgnoreLowerWindow : "+isIgnoreLowerWindow);
			return isIgnoreLowerWindow;
		},
		setIsLaunchingWebApp : function(val) {
			Log.e("[EDEN] [onResumeMgr] [setIsLaunchingWebApp] val : "+val);
			isLaunchingWebApp = val;
			Volt.setTimeout(function() {
				isLaunchingWebApp = false;
			},1000);
		},
		getIsLaunchingWebApp : function() {
			Log.e("[EDEN] [onResumeMgr] [getIsLaunchingWebApp] getIsLaunchingWebApp : "+isLaunchingWebApp);
			return isLaunchingWebApp;
		},
		setIsLaunchOnResumeApp : function(val) {
			Log.e("[EDEN] [onResumeMgr] [setIsLaunchOnResumeApp] val : "+val);
			isLaunchOnResumeApp = val;
		},
		getIsLaunchOnResumeApp : function() {
			Log.e("[EDEN] [onResumeMgr] [getIsLaunchOnResumeApp] isLaunchOnResumeApp : "+isLaunchOnResumeApp);
			return isLaunchOnResumeApp;
		},
		setIsFallEdenUI : function(val) {
			Log.e("[EDEN] [onResumeMgr] [setIsFallEdenUI] val : "+val);
			isFallEdenUI = val;
		},
		getIsFallEdenUI : function() {
			Log.e("[EDEN] [onResumeMgr] [getIsFallEdenUI] isFallEdenUI : "+isFallEdenUI);
			return isFallEdenUI;
		},
	};
}());

exports.lockMgr = (function() {
	var updateLockIconFunc = null;
	
	return {
		registUpdateLockIconFunc : function(func) {
			if(typeof(func) == "function") {
				updateLockIconFunc = func;
			}
		},
		updateAccItemLockIcon : function(isLock, launcherAppData, accAppId) {
			if(typeof(updateLockIconFunc) == "function") {
//				setLockIcon : function(isLock, focusId, listIdex, itemIdex) {
				var launcherId = launcherAppData.appId;
				var accJSIdx = launcherAppData.getJSAcceleratorItemIndex(accAppId);
				var accListIdx = launcherAppData.getNativeAcceleratorListIndex(accJSIdx); 
				var accItemIdx = launcherAppData.getNativeAcceleratorItemIndex(accJSIdx); 
				Log.e("[EDEN] [DAO.js] [lockMgr] [updateAccItemLockIcon] launcherId : "+launcherId+" / accJSIdx : "+accJSIdx+" / accListIdx : "+accListIdx+" / accItemIdx : "+accItemIdx+" / isLock : "+isLock);
				updateLockIconFunc(isLock, launcherId, Number(accListIdx), Number(accItemIdx)); // TODO param
			}
		},
		_panelsCase : function(launcherAppData, cb) {
			var hasAcc = launcherAppData.hasAccelerators();
			if(hasAcc) {
				var accItemIter = launcherAppData.acceleratorIterator();
				while(accItemIter.hasNext()) {
					var accAppData = accItemIter.next();
					var wasAppInfo =  voltapi.WAS.getAppInfo(accAppData.appId);
					if(wasAppInfo != -3 && wasAppInfo != -1) {
						var wasLock = (wasAppInfo.is_lock == 0) ? false : true;
						if(accAppData.isLock != wasLock) {
							this.updateAccItemLockIcon(wasLock, launcherAppData, accAppData.appId);
						}
						accAppData.isLock = wasLock; // UPDATE!!
						
						// FOR default image
						if(typeof(cb) == "function") {
							cb(wasAppInfo);
						}
						// FOR default image
					} else {
						accAppData.isLock = false;
						this.updateAccItemLockIcon(accAppData.isLock, launcherAppData, accAppData.appId);
					}
				}
			}
		},
		updateLauncherLock : function(appId, cb) {
			if(appId) {
				var launcherAppData = appList.getByAppId(appId);
				if(voltapi.WAS.isOpened() == true) {
					if(launcherAppData.appType == "web_app" || launcherAppData.appType == "game_app") { // need to update Lock state
						var wasAppInfo =  voltapi.WAS.getAppInfo(launcherAppData.appId);
						if(wasAppInfo != -3 && wasAppInfo != -1) {
							var wasLock = (wasAppInfo.is_lock == 0) ? false : true;
							if(launcherAppData.isLock != wasLock) {
								Log.e("[EDEN][changeIsLock] launcherAppData.isLock != wasLock ");
								launcherAppData.changeIsLock = 1;
							}
							launcherAppData.isLock = (wasAppInfo.is_lock == 0) ? false : true; // UPDATE!!
							
							if(typeof(cb) == "function") {
								cb(wasAppInfo); // FOR Default Image.......
							}
						} else {
							launcherAppData.isLock = false;
						}
					} else if(launcherAppData.appId == "org.volt.apps" || launcherAppData.appId == "org.volt.games") { // for accelerator
						this._panelsCase(launcherAppData, cb);
					}
				}
			} else {
				//Log.d("[EDEN] [lockMgr] [updateLauncherLock] appList size : "+appList.size());
				var launcherIter = appList.iterator();
				if(voltapi.WAS.isOpened() == true) {
					while(launcherIter.hasNext()) {
						var launcherAppData = launcherIter.next();
						if(launcherAppData.appType == "web_app" || launcherAppData.appType == "game_app") { // need to update Lock state
							var wasAppInfo =  voltapi.WAS.getAppInfo(launcherAppData.appId);
							if(wasAppInfo != -3 && wasAppInfo != -1) {
								var wasLock = (wasAppInfo.is_lock == 0) ? false : true;
								if(launcherAppData.isLock != wasLock) {
									Log.e("[EDEN][changeIsLock] launcherAppData.isLock != wasLock ");
									launcherAppData.changeIsLock = 1;
								}
								launcherAppData.isLock = (wasAppInfo.is_lock == 0) ? false : true; // UPDATE!!
								if(typeof(cb) == "function") {
									cb(wasAppInfo); // FOR Default Image.......
								}
							} else {
								launcherAppData.isLock = false;
							}
						} else if(launcherAppData.appId == "org.volt.apps" || launcherAppData.appId == "org.volt.games") { // for accelerator
							this._panelsCase(launcherAppData, cb);
						}
					}
				}
			}
		},
	};
}());

exports.colorPickMgr = (function() {
	var updateBackgroundColorFunc = null;
	var colorPalette = [ { rgb : colorUtil.hexToRgb("#ffffff", 95), hue : -1}, // default...
	                     { rgb : colorUtil.hexToRgb("#d8d8d8", 95), hue : 0},
	                     { rgb : colorUtil.hexToRgb("#51aec9", 95), hue : 193},
	                     { rgb : colorUtil.hexToRgb("#97b092", 95), hue : 110},
	                     { rgb : colorUtil.hexToRgb("#eeffd2", 95), hue : 83},
	                     { rgb : colorUtil.hexToRgb("#f5e4de", 95), hue : 16},
	                     { rgb : colorUtil.hexToRgb("#b5a9c5", 95), hue : 266},
	                     { rgb : colorUtil.hexToRgb("#999999", 95), hue : 0} ];
	
	return {
		getHue : function(red, green, blue) {
			var min = Math.min(Math.min(red, green), blue);
			var max = Math.max(Math.max(red, green), blue);
			var hue = 0;
			if (max == red) {
				hue = (green - blue) / (max - min);
			} else if (max == green) {
				hue = 2 + (blue - red) / (max - min);
			} else {
				hue = 4 + (red - green) / (max - min);
			}
			hue = hue * 60;
			if (hue < 0) {
				hue = hue + 360;
			}
			return Math.round(hue);
		},
		isLightGrey : function(red, green, blue) {
			var REVISE_VALUE = 10;
			var deltaRedGreen = Math.abs(red - green);
			var deltaGreenBlue = Math.abs(green - blue);
			var deltaBlueRed = Math.abs(blue - red);
			
			return ((deltaRedGreen < REVISE_VALUE) && (deltaGreenBlue < REVISE_VALUE) && (deltaBlueRed < REVISE_VALUE));
		},
		getColorPicking : function(launcherAppId, imageSrc, isAddToHome) {
			var imgWidget = new ImageWidget({
				 width: 167,
				 height: 94, 
				 enableColorPicking: true, 
				 cropMode: "cropCenterMiddle", 
				 src: imageSrc, 
			});
			var _this = this;
			imgWidget.onReady = function (success) {
				var colorPicking = imgWidget.getColorPicking(100);
				var red = colorPicking.color.r;
				var green = colorPicking.color.g;
				var blue = colorPicking.color.b;
				
				var resultColor = colorPalette[0].rgb; // TODO default colorpick?
				
				if(colorPicking.success == true) {
					if (_this.isLightGrey(red, green, blue)) {
						var bwBoundary = 50;
						var avgRgb = (red + green + blue) / 3;
						if (avgRgb > bwBoundary) {
							resultColor = colorPalette[1].rgb;
						} else {
							resultColor = colorPalette[7].rgb;
						}
					} else {
						var hue = _this.getHue(red, green, blue);
						var minDeltaHue = 360;
						var deltaHue = 0;
						var colorPick;
						var index = 0;
						for (var i=1; i < colorPalette.length; i++) {
							deltaHue = Math.abs(hue - colorPalette[i].hue);
							if (deltaHue < minDeltaHue) {
								minDeltaHue = deltaHue;
								resultColor = colorPalette[i].rgb;
								index = i;
							}
						}
					}
					appList.getByAppId(launcherAppId).colorPick = resultColor;
					Log.d("[EDEN] [DAO.js] [colorPickMgr] index : "+index+" / _this.isLightGrey(red, green, blue) : "+(_this.isLightGrey(red, green, blue))+" / colorPalette.length : "+colorPalette.length+" / resultColor : "+JSON.stringify(resultColor));
				} else {
					appList.getByAppId(launcherAppId).colorPick = resultColor;
				}
				if(isAddToHome == true) {
					_this.updateBackgroundColor(appList.getByAppId(launcherAppId).colorPick);
				}
			};
		},
		setUpdateBackgroundColorFunc : function(func, initFocusAppId) {
			if(updateBackgroundColorFunc == null && typeof(func) == "function") {
				Log.d("[EDEN] [DAO.js] [colorPickMgr] --- CALL setUpdateBackgroundColorFunc : "+func);
				updateBackgroundColorFunc = func;
				if(initFocusAppId) {
					// set current focus color pick
					if(appList.getByAppId(initFocusAppId) && appList.getByAppId(initFocusAppId).colorPick) {
//					this.updateBackgroundColor(appList.getByAppId(initFocusAppId).colorPick);
					} else {
//					this.getColorPicking(initFocusAppId, appList.getByAppId(initFocusAppId).launcherNormalIcon,true);
						this.updateBackgroundColor({r: 255, g:255, b:255, a:242.25}); // TODO default
					}
				}
			}
		},
		updateBackgroundColor : function(colorObj) {
			Log.e("[EDEN] [DAO.js] [colorPickMgr] updateBackgroundColor called !");		
			if(exports.ADMgr.isYoutubeRuning() == true)	
			{
				Log.e("[EDEN] [DAO.js] [colorPickMgr] updateBackgroundColor called return!");				
				return;
			}		
		
			if(typeof(updateBackgroundColorFunc) == "function") {
				Log.d("[EDEN] [DAO.js] [colorPickMgr] CALL updateBackgroundColor : "+JSON.stringify(colorObj));
				if(colorObj && colorObj !== null) {
					colorObj.a = 242.25;
					updateBackgroundColorFunc(colorObj);
				}
			}
		}
	};
}());

exports.launcherFocusMgr = (function() {
	var moveLauncherFocusFunc = null;
	var topWindowHint = null;

	return {
		moveLauncherFocusOnCurrentBgContent : function(isSuspend, isDoingMoveFunc) {
//			memory/volt/last_service : app-source, tv-service, tv plus, rvu
//			memory/volt/last_service_app_booting : app_id
			var resultLastService = Vconf.getString("memory/volt/last_service");
			var currentSource = Vconf.getString("memory/eden/source/current_source");
			Log.e("[EDEN] [DAO.js] [launcherFocusMgr] Start lastSourceAppId: " + appList.lastSourceAppId + "/ resultLastService : "+resultLastService + "/ currentSource: " + currentSource);
			var indexOfLauncher = -1;
			var resultLastAppId = "";
			var resultLastGameAppId = "";
			var nativeListIndex = -1;
			var nativeItemIndex = -1;
			var isGame = false;
			var isExistGames = appList.getById("GAMES");
			var visiableAppList = "";
			var wasAppId = "";
			var isMyContents = false;
			var isSearch = false;
			
			try { //for search, my channel
				var mycontentsState = Vconf.getString('memory/mycontents/status');
				Log.e("[EDEN][DAO.js][launcherFocusMgr] myContents: "+mycontentsState);
				if(mycontentsState == 'on') {
					isMyContents = true;
					Log.e("[EDEN][DAO.js][launcherFocusMgr] set isMyContents = true");
					Vconf.setInteger("memory/eden/state_Channel_Tune", 0);
					
				} else if(this.getTopWindowHint() == "org.volt.search-all") {
					resultLastService = "app-source"; 
					appList.lastSourceAppId = "app-source";
					isSearch = true;
					Log.e("[EDEN][DAO.js][launcherFocusMgr] set isSearch = true");
				}
			} catch(e) {
				Log.e("[EDEN][DAO.js][launcherFocusMgr] error: " + e);
			}

			Log.e("[EDEN][DAO.js][launcherFocusMgr] <START> resultLastService : "+resultLastService+" / appList.lastSourceAppId : "+appList.lastSourceAppId+" / isMyContents : "+isMyContents);
			try {
				var viewer_state = Vconf.getString('memory/tv-viewer/viewer_state');
				if(viewer_state == 'pause' && isMyContents == false && (resultLastService === "app-source" || appList.lastSourceAppId == "app-source")) {
					var valueLastServiceAppBooting = Vconf.getString("memory/volt/last_service_app_booting");
					var isExceptionApp = false;
					if(valueLastServiceAppBooting == "org.tizen.ignition" || valueLastServiceAppBooting == "org.tizen.netflix-app") {
						isExceptionApp = true;
						if(valueLastServiceAppBooting == "org.tizen.netflix-app") {
							resultLastAppId = "11101200001";
						} else if(valueLastServiceAppBooting == "org.tizen.ignition") {
							resultLastAppId = "3201512006785";
						}
						Log.e("[EDEN] [launcherFocusMgr] isExceptionApp TRUE! valueLastServiceAppBooting : "+valueLastServiceAppBooting);
					} else {
						resultLastAppId = Vconf.getString("memory/wrt/most_recent_foreground");
					}
					
					resultLastGameAppId = Vconf.getString("memory/volt/last_service_app_resume");
					Log.e("[EDEN] [launcherFocusMgr] resultLastAppId : "+resultLastAppId+" / resultLastGameAppId : "+resultLastGameAppId+" / isExceptionApp : "+isExceptionApp);
					var noWrtAppCondition = (resultLastAppId == "none" || resultLastAppId == undefined || resultLastAppId == "undefined" || resultLastAppId == "" || resultLastAppId == null || resultLastAppId == "null"); 
					var noGameAppCondition = (resultLastGameAppId == "none" || resultLastGameAppId == undefined || resultLastGameAppId == "undefined" || resultLastGameAppId == "" || resultLastGameAppId == null || resultLastGameAppId == "null");
					var bothNoneCondition = (noWrtAppCondition == true && noGameAppCondition == true);
					var bothOkCondition = (noWrtAppCondition == false && noGameAppCondition == false);
					Log.e("[EDEN] [DAO.js] [launcherFocusMgr] condition > noWrtAppCondition :"+noWrtAppCondition+" / noGameAppCondition : "+noGameAppCondition+" / bothNoneCondition :"+bothNoneCondition+" / bothOkCondition :"+bothOkCondition);
					if(bothNoneCondition || bothOkCondition) { // 웹앱 게임앱이 둘다 유효하지 않거나 둘다 앱아이디가 쓰여있거나 
						if(resultLastService == "app-source") { // 앱부팅 앱이 떠있다면
							resultLastAppId = Vconf.getString("memory/volt/last_service_app_booting");
							Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 1111111 // WRT, GPlayer vconf X => app-source! resultLastAppId : "+resultLastAppId);
							
							try {

								Log.e("[EDEN][DAO.js][launcherFocusMgr] Start Watch +++");
								var isVisibleLastAppId = false;
								var visibleAppId = resultLastAppId;
								if(visiableAppList == '') {
									visiableAppList = ex.VDUtilBridge.getAppInfo();
								}

								Log.e("[EDEN][DAO.js][launcherFocusMgr] Start Watch #3 +++");
								Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 1111111 // visiableAppList :"+visiableAppList+" /   type : "+(typeof(visiableAppList)));
								if(visiableAppList == null || visiableAppList == '') {
			//						return;
								} else if(typeof(visiableAppList) == 'object' || typeof(visiableAppList) == 'string') {
									if(typeof(visiableAppList) == 'string') {
										visiableAppList = visiableAppList.split(';');
									}
									for(var v = 0 in visiableAppList) {
										Log.i('[EDEN][DAO.js][launcherFocusMgr] visiableAppList[v]: ' + visiableAppList[v]);
										if(visiableAppList[v] == 'org.volt.apps' || visiableAppList[v] == 'org.volt.games' || visiableAppList[v] == 'org.volt.search-all') {
											visibleAppId = visiableAppList[v];
											if(visibleAppId == resultLastAppId) { // 같으면 보이고 있다는 의미
												isVisibleLastAppId = true;
												break;
											}
										} else {
											var wasAppInfo = voltapi.WAS.getAppInfo(visiableAppList[v]);
											if(wasAppInfo != -3 && wasAppInfo != -1) { // 웹 또는 게임앱이라는 의미
												visibleAppId = wasAppInfo.app_tizen_id;//visiableAppList[v];
												if(wasAppId == '') {
													wasAppId = visibleAppId;
												}
												if(visibleAppId == resultLastAppId) { // 같으면 보이고 있다는 의미
													isVisibleLastAppId = true;
													break;
												}
											}
										}
									}
								}
								Log.e("[EDEN][DAO.js][launcherFocusMgr] Stop Watch ---");
								
							} catch(e) {
								Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 1111111 // visiableAppList ON_JS_ERROR !!!!!!"+e);
							}

							Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 1111111 // ~~ isVisibleLastAppId : "+isVisibleLastAppId);
							if(isVisibleLastAppId == false) {
								if(wasAppId != "") {
									resultLastAppId = wasAppId;
								} else {
									resultLastAppId = visibleAppId;
								}
								resultLastAppId = visibleAppId;
							}
							if(isSearch == true) {
								resultLastAppId = 'org.volt.search-all';
							}
							Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 1111111 // >> wasAppId : "+wasAppId+" / resultLastAppId : "+resultLastAppId+" / visibleAppId : "+visibleAppId);
							
							// Exception............................. for Netflix, Amazon
							if(resultLastAppId == "org.tizen.netflix-app") {
								resultLastAppId = "11101200001";
							} else if(resultLastAppId == "org.tizen.ignition") {
								resultLastAppId = "3201512006785";
								// Exception............................. for Netflix, Amazon
							}else if(resultLastAppId.indexOf('org.tizen.cloud') == 0) {
								resultLastAppId = Vconf.getString("memory/volt/last_service_app_booting");
							} else {
								var lastAppInfo = voltapi.WAS.getAppInfo(resultLastAppId);
								Log.e("[EDEN] [DAO.js] [launcherFocusMgr] resultLastAppId : "+resultLastAppId+" / was getAppInfo :"+lastAppInfo+" / app_id >> "+lastAppInfo.app_id);
								if(lastAppInfo != -1 && lastAppInfo != -3) {
									resultLastAppId = lastAppInfo.app_id;
									if(lastAppInfo.is_premium_game == 2 && isExistGames) {
										isGame = true;
									}
								}
							}
							
							Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [afterGetAppInfo] last_service_app_booting >> resultLastAppId : "+resultLastAppId+" / isGame : "+isGame);
						}
						indexOfLauncher = appList.indexOfByAppId(resultLastAppId);
						Log.e("[EDEN] [DAO.js] [launcherFocusMgr] indexOfLauncher: " + indexOfLauncher);
						
					} else {
						Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 33333333 // WRT, GPlayer vconf O !!!!!!");
						if(noWrtAppCondition == true && noGameAppCondition == false) { // exist game appId
							resultLastAppId = resultLastGameAppId;
							isGame = true;
							Log.e("[EDEN] [DAO.js] [launcherFocusMgr] change resultLastAppId ! exist game appId !!!! "+resultLastAppId);
						} else if(noWrtAppCondition == false && noGameAppCondition == true) { // exist web(wrt) appId
		//					resultLastAppId = resultLastAppId; // nothing
						}
							
						var lastAppInfo = voltapi.WAS.getAppInfo(resultLastAppId);
						Log.e("[EDEN] [DAO.js] [launcherFocusMgr] resultLastAppId : "+resultLastAppId+" / was getAppInfo :"+lastAppInfo+" / app_id >> "+lastAppInfo.app_id);
						if(lastAppInfo != -1 && lastAppInfo != -3) {
							resultLastAppId = lastAppInfo.app_id;
							if(isGame == false && lastAppInfo.is_premium_game == 2 && isExistGames) {
								isGame = true;
							}
						}
						
						///////////////////////////////////// check visiable
						if(isGame == false) {
							try {
								var isVisibleLastAppId = false;
								var visibleAppId = resultLastAppId;
								if(visiableAppList == "") {
									visiableAppList = ex.VDUtilBridge.getAppInfo();
								}
								Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 33333333 // visiableAppList :"+visiableAppList+" /   type : "+(typeof(visiableAppList)));
								if(visiableAppList == null || visiableAppList == '') {
//									return;
								} else if(typeof(visiableAppList) == 'object' || typeof(visiableAppList) == 'string') {
									if(typeof(visiableAppList) == 'string') {
										visiableAppList = visiableAppList.split(';');
									}
									for(var v = 0 in visiableAppList) {
										var _appId = visiableAppList[v];
										if(visiableAppList[v] == "org.volt.apps" || visiableAppList[v] == "org.volt.games") {
											visibleAppId = visiableAppList[v];
											if(visibleAppId == resultLastAppId) { // 같으면 보이고 있다는 의미
												isVisibleLastAppId = true;
												break;
											}
										} else {
											if(visiableAppList[v] == "org.tizen.netflix-app") {
												visibleAppId = "11101200001";
											} else if(visiableAppList[v] == "org.tizen.ignition") {
												visibleAppId = "3201512006785";
											} else if(visiableAppList[v].indexOf('org.tizen.cloud') == 0) {
												visibleAppId = Vconf.getString("memory/volt/last_service_app_booting");
											}else {
												var wasAppInfo = voltapi.WAS.getAppInfo(_appId);
												if(wasAppInfo != -3 && wasAppInfo != -1) { // 웹 또는 게임앱이라는 의미
													visibleAppId = wasAppInfo.app_id;//app_tizen_id;//visiableAppList[v];
												} else {
													visibleAppId = visiableAppList[v];
												}
											}
											if(wasAppId == "") {
												wasAppId = visibleAppId;
											}
											
											Log.e("[EDEN] [DAO.js] [launcherFocusMgr] ====== visiableAppList[v] :"+visiableAppList[v]+" / visibleAppId : "+visibleAppId);

											if(visibleAppId == resultLastAppId) { // 같으면 보이고 있다는 의미
												isVisibleLastAppId = true;
												break;
											}
										}
									}
								}
							} catch(e) {
								Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 33333333 // visiableAppList ON_JS_ERROR !!!!!!"+e);
							}

							Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 33333333 // ~~~~~~~ isVisibleLastAppId : "+isVisibleLastAppId);
							if(isVisibleLastAppId == false) {
								if(wasAppId != "") {
									resultLastAppId = wasAppId;
								} else {
									resultLastAppId = visibleAppId;
								}
							}
							if(isSearch == true) {
								resultLastAppId = 'org.volt.search-all';
							}
							Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 33333333 // isVisibleLastAppId is false, resultLastAppId : "+resultLastAppId+" / visibleAppId: "+visibleAppId+" / wasAppId : "+wasAppId);
						}
						///////////////////////////////////// check visiable
						
						indexOfLauncher = appList.indexOfByAppId(resultLastAppId);
						Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [afterGetAppInfo]  last_service_app_booting >> resultLastAppId : "+resultLastAppId+" / isGame : "+isGame+" / indexOfLauncher : "+indexOfLauncher);
						if(indexOfLauncher == -1) {
							if(isGame) {
								indexOfLauncher = appList.indexOfByAppId("org.volt.games");
								Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [afterGetAppInfo]  1111 last_service_app_booting >> resultLastAppId : "+resultLastAppId+" / isGame : "+isGame+" / indexOfLauncher : "+indexOfLauncher);
								resultLastAppId = "org.volt.games";
								nativeListIndex = appList.getNativeLauncherListIndex();
								nativeItemIndex = appList.getNativeLauncherItemIndex(nativeListIndex, resultLastAppId);
							} else {
								indexOfLauncher = appList.indexOfByAppId("org.volt.apps");
								resultLastAppId = "org.volt.apps";
								nativeListIndex = appList.getNativeLauncherListIndex();
								nativeItemIndex = appList.getNativeLauncherItemIndex(nativeListIndex, resultLastAppId);
								Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [afterGetAppInfo]  2222 last_service_app_booting >> resultLastAppId : "+resultLastAppId+" / isGame : "+isGame+" / indexOfLauncher : "+indexOfLauncher);
							}
							Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [afterGetAppInfo]  33333 last_service_app_booting >> resultLastAppId : "+resultLastAppId+" / isGame : "+isGame+" / indexOfLauncher : "+indexOfLauncher);
						}
					}
				} else {
					// tv-service !!!!!!!!!!!!!!!!!!!!!!!!!!!!!
					Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 2222222! // WRT, GPlayer vconf X => other .... tv or vc-source or isMyContents=true ");
					
					/////////// FOR BROWSER
					var browserState = Vconf.getInteger("memory/browser_service/browser_state");
					Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] -- BROWSER CONDITION : "+browserState);
					if(browserState == 1 && ex.VDUtilBridge.checkAppIsRunning("org.tizen.browser") === true) {
						resultLastAppId = "org.tizen.browser";
						indexOfLauncher = appList.indexOfByAppId(resultLastAppId);
						Log.e("[EDEN] [DAO.js] [launcherFocusMgr] --- BROWSER ON SCREEN ! "+resultLastService+"! resultLastAppId : "+resultLastAppId+" / indexOfLauncher :"+indexOfLauncher);
					} else {
						resultLastAppId = appList.lastSourceAppId;
						
						// if dlna currnetKey name, delete 'uuid:'
						if(resultLastAppId != null && resultLastAppId.indexOf("uuid:") >= 0) {
							resultLastAppId = resultLastAppId.replace(/uuid:/g, '');
						}											
						
						Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [Before] "+resultLastService+"! resultLastAppId : "+resultLastAppId+" / appList.getById(resultLastAppId) : "+appList.getById(resultLastAppId));
						
						if(resultLastAppId == null || resultLastAppId === "app-source") {
							var sourceIdx = sourceMan.getSource();
							var deviceType = ex.SourceBridge.getDeviceType(sourceIdx);
							var isSTB = sourceMan.checkIsSTBBySourceNum(sourceIdx);
							Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check] 3333333! sourceIdx: " + sourceIdx + "/ isSTB: " + isSTB);
							if(sourceIdx != 0 && isSTB === true) {
								appList.lastSourceAppId = "STB";
							} else {
								var currentTVSource = Vconf.getString("memory/volt/last_service");
								Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check]currentTVSource : " + currentTVSource);
								
								if(currentTVSource == 'vc-service'){
									appList.lastSourceAppId = "TVPLUS";
								}
								else{
									appList.lastSourceAppId = "SOURCE-" + sourceIdx + "-LAUNCHER";
								}
							}
							resultLastAppId = appList.lastSourceAppId;
						}
						Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [check]resultLastAppId : " + resultLastAppId);
						
						var isMyChannel = Vconf.getInteger("memory/eden/state_Channel_Tune") == 1 ? true : false;
						if(isMyChannel){
							resultLastAppId = "MyChannel";
						}

						if ( resultLastService === 'vc-service' && isMyContents == false ) { 
							resultLastAppId = 'TVPLUS';
						}else if(resultLastService == "tv-service" && isMyContents == false){
							var sourceNum = ex.SourceBridge.getSource();
							if(sourceNum == 0){
								resultLastAppId = "SOURCE-0-LAUNCHER";
							}else if(sourceNum > 0 && appList.lastSourceAppId == 'STB'){
								resultLastAppId = 'STB';
							}
						}

						if(appList.getById(resultLastAppId)) {
							resultLastAppId = appList.getById(resultLastAppId).appId;
						}
			
						indexOfLauncher = appList.indexOfByAppId(resultLastAppId);
						Log.e("[EDEN] [DAO.js] [launcherFocusMgr] "+resultLastService+"! resultLastAppId : "+resultLastAppId+" / indexOfLauncher :"+indexOfLauncher);
					}
				}
				
				if(indexOfLauncher == -1) {
					Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [moveLauncherFocusOnCurrentBgContent] GO TO SOURCE LAUNCHER TILE");
					nativeListIndex = 0; // GO TO SOURCE LAUNCHER
					nativeItemIndex = 1;
					indexOfLauncher = 1;
					resultLastAppId = "source";
				}else if(indexOfLauncher == 2){ //SEARCH
					nativeListIndex = 0; 
					nativeItemIndex = 2;
				}else{
					nativeListIndex = appList.getNativeLauncherListIndex();
					nativeItemIndex = appList.getNativeLauncherItemIndex(nativeListIndex, resultLastAppId);
				}
				
				if(indexOfLauncher != -1) {
					Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [moveLauncherFocusOnCurrentBgContent] nativeListIndex : "+nativeListIndex+" / nativeItemIndex : "+nativeItemIndex+" / isDoingMoveFunc : "+isDoingMoveFunc);
					if(typeof(moveLauncherFocusFunc) == "function" && isDoingMoveFunc != false) {
						moveLauncherFocusFunc(resultLastAppId, indexOfLauncher, nativeListIndex, nativeItemIndex, isSuspend); // TODO appId, jsIndex, listIndex, itemIndex
						if(appList.get(indexOfLauncher) && appList.get(indexOfLauncher).colorPick != undefined) {
							exports.colorPickMgr.updateBackgroundColor(appList.get(indexOfLauncher).colorPick);
						} else {
							Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [moveLauncherFocusOnCurrentBgContent] appData or colorPick is undefined");
						}
					}
				}
				var resultIndexObj = {
					lastAppId : resultLastAppId,
					launcherIndexJS : indexOfLauncher,
					listIndexNative : nativeListIndex,
					itemIndexNative : nativeItemIndex,
				};
				return resultIndexObj;
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [moveLauncherFocusOnCurrentBgContent] ON_JS_ERROR : "+e);
				var resultIndexObj = {
						lastAppId : "",
						launcherIndexJS : -1,
						listIndexNative : -1,
						itemIndexNative : -1,
				};
				return resultIndexObj;
			}
		},
		registMoveLauncherFocusFunc : function(func) {
			if(typeof(func) == "function") {
				Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [registMoveLauncherFocusFunc] SET moveLauncherFocusFunc !");
				moveLauncherFocusFunc = func;
			}
		},
		setNoneAppResumeVconf : function(logText) {
			var resumeVconfVal = Vconf.getString("memory/volt/last_service_app_resume");
			var resumeVconfValCondition = (resumeVconfVal == "none" || resumeVconfVal == undefined || resumeVconfVal == "undefined" || resumeVconfVal == "" || resumeVconfVal == null || resumeVconfVal == "null");
			Log.e("[EDEN] [DAO.js] [launcherFocusMgr] ["+logText+"] [setNoneAppResumeVconf] resumeVconfVal : "+resumeVconfVal+" / resumeVconfValCondition : "+resumeVconfValCondition);
			if(resumeVconfValCondition == true) {
				// nothing
				Log.e("[EDEN] [DAO.js] [launcherFocusMgr] ["+logText+"] [setNoneAppResumeVconf] -------- nothing--------");
			} else {
				Vconf.setString("memory/volt/last_service_app_resume", "none");
				var resultResumeVconfVal = Vconf.getString("memory/volt/last_service_app_resume");
				Log.e("[EDEN] [DAO.js] [launcherFocusMgr] ["+logText+"] [setNoneAppResumeVconf] <result> ResumeVconfVal : "+resultResumeVconfVal);
			}
		},
		checkTickerApp : function(appId) {
			var result = false;
			if(voltapi.WAS.isOpened() == true) {
				var wasAppInfo =  voltapi.WAS.getAppInfo(appId);
				Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [checkTickerApp] -- wasAppInfo : "+wasAppInfo);
				if(wasAppInfo != -3 && wasAppInfo != -1) {
					if(wasAppInfo.is_ticker == 1 || wasAppInfo.is_hidden == 1) {
						result = true;
					}
				}
			}
			Log.e("[EDEN] [DAO.js] [launcherFocusMgr] [checkTickerApp] -- is_ticker result : "+result);
			return result;
		},
		getTopWindowHint : function() {
			Log.i("[EDEN][DAO.js][launcherFocusMgr][getTopWindowHint] topWindowHint : "+topWindowHint);
			return topWindowHint;
		},
		setTopWindowHint : function(val) {
			topWindowHint = val;
			Log.i("[EDEN][DAO.js][launcherFocusMgr][setTopWindowHint] topWindowHint : "+topWindowHint);
		},
	};
}());

exports.keyEventFlagMgr = (function() {
	var flagMap = { addToHomeAnimation : false };
	
	return {
		resetAllKeyEventFlag : function() {
			for(var i in flagMap) {
				flagMap[i] = false;
				Log.e("[EDEN] [DAO.js] [keyEventFlagMgr] [resetAllKeyEventFlag] flagMap["+i+"] = false");
			}
		},
		setIsDoingFlag : function(key, val) {
			flagMap[key] = val;
			Log.e("[EDEN] [DAO.js] [keyEventFlagMgr] [setIsDoingFlag] <SET> flagMap["+key+"] = "+val);
			if(val == true) {
			//	this.autoResetFlag(key);
			}
		},
		getIsDoingFlag : function(key) {
			var val = flagMap[key];
			Log.e("[EDEN] [DAO.js] [keyEventFlagMgr] [getIsDoingFlag] <GET> flagMap["+key+"] = "+val);
			return val;
		},
		autoResetFlag : function(key) {
			Volt.setTimeout(function() {
				flagMap[key] = false;
				Log.e("[EDEN] [DAO.js] [keyEventFlagMgr] [autoResetFlag] flagMap["+key+"] = FALSE after 4s !!!!!!!");
			}, 4000);
		}
	};
}());

exports.bridgeInitMgr = (function() {
	var flagMap = {
		WASBridge : false,
		VDUtilBridge : false,
		NetworkBridge : false,
		ViewingBridge : false,
		AulGroupBridge : false, // For return scenario
	};
	var initFuncMap = {
		WASBridge : null,
		VDUtilBridge : null,
		NetworkBridge : null,
		ViewingBridge : null,
		AulGroupBridge : null, // For return scenario
	};
	
	return {
		registInitFunc : function(key, func) {
			if(typeof(func) == "function") {
				initFuncMap[key] = func;
				Log.e("[EDEN] [DAO.js] [bridgeInitMgr] [registInitFunc] <SET> initFuncMap["+key+"]");
			}
		},
		callInitFunc : function(key, logText) {
			var logText = logText || "";
			var checkType = typeof(initFuncMap[key]);
			var isCalledInitFunc = this.getIsCalledFlag(key);
			var test = (checkType == "function");
			Log.e("[EDEN] [DAO.js] [bridgeInitMgr] [callInitFunc] key : "+key+" / isCalledInitFunc : "+isCalledInitFunc+" / checkType : "+checkType+" / checkType function? "+test);
			if(isCalledInitFunc == false && checkType == "function") {
				Log.e("[EDEN] [DAO.js] [bridgeInitMgr] [registInitFunc] <CALL> initFuncMap["+key+"] / logText : "+logText);
				initFuncMap[key]();
				this.setIsCalledFlag(key, true);
			} else {
				Log.e("[EDEN] [DAO.js] [bridgeInitMgr] [callInitFunc] already CALLED init FUNC OR checkType is not function >> "+key+" / logText: "+logText+" / checkType : "+checkType);
			}
		},
		setIsCalledFlag : function(key, val) {
			flagMap[key] = val;
			Log.e("[EDEN] [DAO.js] [bridgeInitMgr] [setIsCalledFlag] <SET> flagMap["+key+"] = "+val);
		},
		getIsCalledFlag : function(key) {
			var val = flagMap[key];
			Log.e("[EDEN] [DAO.js] [bridgeInitMgr] [getIsCalledFlag] <GET> flagMap["+key+"] = "+val);
			return val;
		},
	};
}());

exports.thumbnailMgr = (function() {
	var loadFailedMap = {};
	var changeLauncherThumbnailFunc = null;
	var changeAcceleratorThumbnailFunc = null;
	var launcherDefaultIconFunc = null;
	var acceleratorDefaultIconFunc = null;
	var removeLauncherDefaultIconFunc = null;
	var removeAcceleratorDefaultIconFunc = null;
	var DEFAULT_IMAGE_PATH_MAP = {
			"org.volt.apps" : {
				LAUNCHER_NORMAL : "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/default/eden_launcher_default_icon_apps_n.png",
				LAUNCHER_FOCUSED : "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/default/eden_launcher_default_icon_apps_f.png",
				ACCELERATOR : "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/default/eden_acc_default_icon_apps_n.png"
			},
			"org.volt.games" : {
				LAUNCHER_NORMAL : "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/default/eden_launcher_default_icon_games_n.png",
				LAUNCHER_FOCUSED : "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/default/eden_launcher_default_icon_games_f.png",
				ACCELERATOR : "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/default/eden_acc_default_icon_games_n.png"
			},
			"pxdb" : {
				LAUNCHER_NORMAL : "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/default/eden_launcher_default_icon_apps_n.png",
				LAUNCHER_FOCUSED : "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/default/eden_launcher_default_icon_apps_f.png",
				ACCELERATOR : "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/default/eden_acc_default_icon_content_4_3_n.png",
				ACCELERATOR_16_9 : "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/default/eden_acc_default_icon_content_16_9_n.png",
				ACCELERATOR_4_3 : "/usr/apps/org.volt.firstscreen/bin/src_original/new_resource/default/eden_acc_default_icon_content_4_3_n.png"
			},
	};
	
	return {
		registChangeLauncherThumbnailFunc : function(func) {
			if(typeof(func) == "function") {
				changeLauncherThumbnailFunc = func;
				Log.d("[EDEN] [DAO.js] [thumbnailMgr] registChange<Launcher>ThumbnailFunc");
			}
		},
		registChangeAcceleratorThumbnailFunc : function(func) {
			if(typeof(func) == "function") {
				changeAcceleratorThumbnailFunc = func;
				Log.d("[EDEN] [DAO.js] [thumbnailMgr] registChange<Accelerator>ThumbnailFunc");
			}
		},
		registSetLauncherDefaultIconFunc : function(func) {
			if(typeof(func) == "function") {
				launcherDefaultIconFunc = func;
				Log.d("[EDEN] [DAO.js] [thumbnailMgr] registSet<Launcher>DefaultIconFunc");
			}
		},
		registSetAcceleratorDefaultIconFunc : function(func) {
			if(typeof(func) == "function") {
				acceleratorDefaultIconFunc = func;
				Log.d("[EDEN] [DAO.js] [thumbnailMgr] registSet<Accelerator>DefaultIconFunc");
			}
		},
		registRemoveLauncherDefaultIconFunc : function(func) {
			if(typeof(func) == "function") {
				removeLauncherDefaultIconFunc = func;
				Log.d("[EDEN] [DAO.js] [thumbnailMgr] registRemove<Launcher>DefaultIconFunc");
			}
		},
		registRemoveAcceleratorDefaultIconFunc : function(func) {
			if(typeof(func) == "function") {
				removeAcceleratorDefaultIconFunc = func;
				Log.d("[EDEN] [DAO.js] [thumbnailMgr] registRemove<Accelerator>DefaultIconFunc");
			}
		},
		pushLoadFailedMap : function(obj) { // type : "accelerator", launcherFocusId : focusId, appId : appData.appId, appData : appData
			if(obj && obj.appId && obj.appData) {
				var appId = obj.appData.appId;
				loadFailedMap[appId] = obj; //{ appData : obj.appData };
				Log.e("[EDEN] [DAO.js] [thumbnailMgr] [pushLoadFailedMap] appId : "+appId+" / exist : "+loadFailedMap[appId]);
			}
		},
		popLoadFailedMap : function(appId) {
			delete loadFailedMap[appId];
			Log.d("[EDEN] [DAO.js] [thumbnailMgr] [popHelpTextAreaMap] appId : "+appId+" / val : "+loadFailedMap[appId]);
		},
		needUpdateLocalThumbnail : function(appId) {
			if(loadFailedMap[appId]) {
				Log.e("[EDEN] [DAO.js] [thumbnailMgr] [needUpdateLocalThumbnail] appId : "+appId+" / exist : "+loadFailedMap[appId]);
				return true;
			} else {
				return false;
			}
		},
		updateLocalThumbnail : function(wasAppInfo) {
			if(wasAppInfo != -3 && wasAppInfo != -1 && wasAppInfo) {
				var appId = wasAppInfo.app_id;
				var isContainsLauncher = appList.containsByAppId(appId);
				var appData = null;
				var position = "";
				var launcherFocusId = "";
				var thumbnailPath = "";
				Log.d("[EDEN] [DAO.js] [thumbnailMgr] [updateLocalThumbnail] ----- check ---- appId : "+appId+" /  wasAppInfo : "+wasAppInfo+" / isContainsLauncher : "+isContainsLauncher);
				if(wasAppInfo.is_premium_game == 2) {
					launcherFocusId = "org.volt.games";
				} else {
					launcherFocusId = "org.volt.apps";
				}
				
				if(isContainsLauncher == true) {
					appData = appList.getByAppId(appId);
					position = "launcher";
					thumbnailPath = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_LAUNCHER_NORMAL_SIZE); //TODO [WAS_IMAGE] WAS getAppInfo했을 때 167x94 사이즈 이미지를 사용해야함
				} else {
					var launcherAppData = appList.getByAppId(launcherFocusId);
					appData = launcherAppData.getAcceleratorItemByAppId(appId);
					if(appData == false) {
						Log.e("[EDEN] [DAO.js] [thumbnailMgr] [updateLocalThumbnail] --------------getAcceleratorItemByAppId >> "+launcherFocusId+" ----------------------------- appData is FALSE ! RETURN !");
						return;
					}
					position = "accelerator";
					thumbnailPath = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_ACCELERATOR_NORMAL_SIZE); //TODO [WAS_IMAGE] WAS getAppInfo했을 때 250x250 사이즈 이미지를 사용해야함
					Log.e("[EDEN] [DAO.js] [thumbnailMgr] [updateLocalThumbnail] --- launcherFocusId : "+launcherFocusId+" / appData : "+appData+" / position : "+position);
				}
				
				if(appData) {
					Log.e("[EDEN] [DAO.js] [thumbnailMgr] [updateLocalThumbnail] CALL changeThumbnail // appId : "+appData.appId+" / launcherFocusId : "+launcherFocusId+" / thumbnailPath : "+thumbnailPath);
					this.changeThumbnail("normal", position, appData, launcherFocusId, thumbnailPath);
					this.saveLocalThumbnailPath(position, appData, wasAppInfo, launcherFocusId);
					this.popLoadFailedMap(appData.appId);
				}
			}
		},
		changeThumbnail : function(type, position, appData, launcherFocusId, thumbnailPath) {
			Log.e("[EDEN] [DAO.js] [thumbnailMgr] changeThumbnail >> param / type : "+type+" / position : "+position+" / appData.appId : "+appData.appId+" / launcherFocusId : "+launcherFocusId);
			
			if(appData) {
				if(type == "default") { /////////////////////////////////////////// default!!!!!!!!!!!!!!!!!!
					if(position == "launcher") {
						if(appData.appType == "web_app") {
							thumbnailPath = DEFAULT_IMAGE_PATH_MAP["org.volt.apps"].LAUNCHER_FOCUSED;
						} else if(appData.appType == "game_app") {
							thumbnailPath = DEFAULT_IMAGE_PATH_MAP["org.volt.games"].LAUNCHER_FOCUSED;
						} else {
							thumbnailPath = DEFAULT_IMAGE_PATH_MAP["org.volt.apps"].LAUNCHER_FOCUSED;
						}
						
//						if(typeof(launcherDefaultIconFunc) == "function") {
//							var result = launcherDefaultIconFunc(appData.appId, thumbnailPath);
//							Log.e("[EDEN] [DAO.js] [thumbnailMgr] CALL changeThumbnail >> launcher ! result : "+result+" / launcherFocusId : "+launcherFocusId+" / thumbnailPath : "+thumbnailPath);
//						}
						if(typeof(changeLauncherThumbnailFunc) == "function") {
							var result = changeLauncherThumbnailFunc(appData.appId, thumbnailPath);
							Log.e("[EDEN] [DAO.js] [thumbnailMgr] CALL changeThumbnail >> launcher ! result : "+result+" / launcherFocusId : "+launcherFocusId+" / appData.appId : "+appData.appId+" / thumbnailPath : "+thumbnailPath);
						}
					} else {
						var defaultImageLauncherId = "org.volt.apps";
						if(appData.appType == "web_app") {
							defaultImageLauncherId = "org.volt.apps";
						} else if(appData.appType == "game_app") {
							defaultImageLauncherId = "org.volt.games";
						} else {
							defaultImageLauncherId = "pxdb";
						}
						if(defaultImageLauncherId == "pxdb") {
							Log.e("[EDEN] [DAO.js] [thumbnailMgr] ######### appData.iconSize.w : "+appData.iconSize.w+" / appData.width : "+appData.width+" / appData.iconSize.h : "+appData.iconSize.h+" / appData.iconSize : "+appData.iconSize);
							if(appData.iconSize.w > 440) {
								thumbnailPath = DEFAULT_IMAGE_PATH_MAP[defaultImageLauncherId].ACCELERATOR;
							} else {
								thumbnailPath = DEFAULT_IMAGE_PATH_MAP[defaultImageLauncherId].ACCELERATOR_16_9;
							}
						} else {
							thumbnailPath = DEFAULT_IMAGE_PATH_MAP[defaultImageLauncherId].ACCELERATOR;
						}
						var launcherAppData = appList.getByAppId(launcherFocusId);
						var accJSIdx = launcherAppData.getJSAcceleratorItemIndexById(appData.id);
						var accListIdx = launcherAppData.getNativeAcceleratorListIndex(accJSIdx); 
						var accItemIdx = launcherAppData.getNativeAcceleratorItemIndex(accJSIdx); 
						Log.e("[EDEN] [DAO.js] [thumbnailMgr] ----- accJSIdx : "+accJSIdx+" / accListIdx : "+accListIdx+" / accItemIdx : "+accItemIdx+" / appData.id : "+appData.id+" / accItemName: "+appData.name+" / thumbnailPath : "+thumbnailPath);
						
//						if(typeof(acceleratorDefaultIconFunc) == "function") {
//							var result = acceleratorDefaultIconFunc(launcherFocusId, Number(accListIdx), Number(accItemIdx), thumbnailPath);
//							Log.e("[EDEN] [DAO.js] [thumbnailMgr] CALL changeThumbnail >> accelerator  ! result : "+result);
//						}
						if(typeof(changeAcceleratorThumbnailFunc) == "function") {
							var result = changeAcceleratorThumbnailFunc(launcherFocusId, Number(accListIdx), Number(accItemIdx), thumbnailPath);
							Log.e("[EDEN] [DAO.js] [thumbnailMgr] CALL changeThumbnail >> accelerator  ! result : "+result);
						}
					}
				} else if(type == "normal") { /////////////////////////////////////////// normal!!!!!!!!!!!!!!!!!!
					// TODO need tp update appList local Data !!
					if(position == "launcher") {
//						if(typeof(removeLauncherDefaultIconFunc) == "function") {
//							var result = removeLauncherDefaultIconFunc(appData.appId);
//							Log.e("[EDEN] [DAO.js] [thumbnailMgr] CALL removeLauncherDefaultIconFunc >> launcher ! result : "+result+" / launcherFocusId : "+launcherFocusId);
//						}
						if(typeof(changeLauncherThumbnailFunc) == "function") {
							var result = changeLauncherThumbnailFunc(appData.appId, thumbnailPath);
							Log.e("[EDEN] [DAO.js] [thumbnailMgr] CALL changeThumbnail >> launcher ! result : "+result+" / launcherFocusId : "+launcherFocusId+" / thumbnailPath : "+thumbnailPath);
						}
					} else if(position == "accelerator") {
						var launcherAppData = appList.getByAppId(launcherFocusId);
						var accJSIdx = launcherAppData.getJSAcceleratorItemIndex(appData.appId);
						var accListIdx = launcherAppData.getNativeAcceleratorListIndex(accJSIdx); 
						var accItemIdx = launcherAppData.getNativeAcceleratorItemIndex(accJSIdx); 
						Log.d("[EDEN] [DAO.js] [thumbnailMgr] ----- accJSIdx : "+accJSIdx+" / accListIdx : "+accListIdx+" / accItemIdx : "+accItemIdx+" / accItemName: "+appData.name);
						
//						if(typeof(removeAcceleratorDefaultIconFunc) == "function") {
//							var result = removeAcceleratorDefaultIconFunc(launcherFocusId, Number(accListIdx), Number(accItemIdx));
//							Log.e("[EDEN] [DAO.js] [thumbnailMgr] CALL removeAcceleratorDefaultIconFunc >> accelerator  ! result : "+result+" / accListIdx : "+accListIdx+" / accItemIdx :"+accItemIdx);
//						}
						if(typeof(changeAcceleratorThumbnailFunc) == "function") {
							var result = changeAcceleratorThumbnailFunc(launcherFocusId, Number(accListIdx), Number(accItemIdx), thumbnailPath);
							Log.e("[EDEN] [DAO.js] [thumbnailMgr] CALL changeThumbnail >> accelerator  ! result : "+result);
						}
					}
				}
			}
		},
		saveLocalThumbnailPath : function(position, appData, wasAppInfo, launcherFocusId) {
			///////////////////// TODO WAS getAppInfo Icon Path !!!!!!!!!!!
			appData.launcherNormalIcon = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_LAUNCHER_NORMAL_SIZE); // TODO [WAS_IMAGE] WAS getAppInfo했을 때 167x94 사이즈 이미지를 사용해야함
			appData.launcherFocusedIcon = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_LAUNCHER_FOCUSED_SIZE); // TODO [WAS_IMAGE] WAS getAppInfo했을 때 217x122 사이즈 이미지를 사용해야함
			appData.acceleratorNormalIcon = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_ACCELERATOR_NORMAL_SIZE); // TODO [WAS_IMAGE] WAS getAppInfo했을 때 250x250 사이즈 이미지를 사용해야함
			appData.icon = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_LAUNCHER_NORMAL_SIZE); // TODO [WAS_IMAGE] WAS getAppInfo했을 때 167x94 사이즈 이미지를 사용해야함
			appData.downIcon = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_LAUNCHER_FOCUSED_SIZE); // TODO [WAS_IMAGE] WAS getAppInfo했을 때 217x122 사이즈 이미지를 사용해야함
			///////////////////// TODO WAS getAppInfo Icon Path !!!!!!!!!!!
			exports.localAppData.save();
			
			var serverAppDataId = "";
			if(launcherFocusId == "org.volt.apps") {
				serverAppDataId = "APPS";
			} else if(launcherFocusId == "org.volt.games") {
				serverAppDataId = "GAMES";
			}
			var launcherServerAppArray = exports.serverAppData.getServerAppData(serverAppDataId);
			Log.e("[EDEN] [DAO.js] [thumbnailMgr] saveLocalThumbnailPath >> serverAppDataId : "+serverAppDataId+" / launcherFocusId : "+launcherFocusId+" / launcherServerAppArray : "+launcherServerAppArray+" / type : "+typeof(launcherServerAppArray));
			if(launcherServerAppArray && launcherServerAppArray.length > 0) {
				for(var i = 0; i < launcherServerAppArray.length; i++) {
					if(launcherServerAppArray[i].appId == appData.appId) {
						launcherServerAppArray[i] = appData;
						Log.e("[EDEN] [DAO.js] [thumbnailMgr] saveLocalThumbnailPath >> launcherServerAppArray["+i+"] : "+JSON.stringify(launcherServerAppArray[i]));
						exports.serverAppData.save();
						break;
					}
				}
			}
		},
	}
}());

exports.iconUpdateMgr = (function() {
	var launcherIconUpdateFunc = null;
	var acceleratorIconUpdateFunc = null;
	var acceleratorZoomIconUpdateFunc = null;
	var isChanged = false;
	
	return {
		getRiseFlag : function() {
			var result = true;
			var resultAutoStart = Vconf.getInteger("db/menu/smart_hub/ontvsetting/auto_start");
			var resultDefaultDisclaimeragree = Vconf.getInteger("db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree");
			if(resultAutoStart == 0 || resultDefaultDisclaimeragree == 0) {
				result = false;
			}
			return result;
		},
		setChanged : function(val) {
			isChanged = val;
			Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [setChanged] isChanged : "+isChanged);
			
		},
		getChanged : function() {
			Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [getChanged] isChanged : "+isChanged);
			return isChanged;
		},
		registLauncherIconUpdateFunc : function(func) {
			if(typeof(func) ==  "function") {
				// param : (launcherId, uri, focusUri) 
				launcherIconUpdateFunc = func;
				Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [registLauncherIconUpdateFunc] regist success");
			}
		},
		registAcceleratorIconUpdateFunc : function(func) {
			if(typeof(func) ==  "function") {
				// param : (acceleratorId, listIndex, itemIndex, uri) 
				acceleratorIconUpdateFunc = func;
				Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [registAcceleratorIconUpdateFunc] regist success");
			}
		},
		registAcceleratorZoomIconUpdateFunc : function(func) {
			if(typeof(func) ==  "function") {
				// param : (acceleratorId, listIndex, itemIndex, 'zoomImage', uri)
				acceleratorZoomIconUpdateFunc = func;
				Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [registAcceleratorZoomIconUpdateFunc] regist success");
			}
		},
		updateWasIcon : function() {
			try {
				if(voltapi.WAS.isOpened() == false) {
					Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [updateWasIcon] do not open WAS bridge, return");
					return;
				}
				this._updateLauncherIcon();
				this._updateAcceleratorIcon();
				exports.localAppData.save();
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [updateWasIcon] ON_JS_ERROR :"+e);
			}
		},
		_updateIconData : function(targetAppData, wasAppInfo) {
			if(wasAppInfo.firstscreen_icon_dir == undefined || wasAppInfo.firstscreen_icon_dir == "" || wasAppInfo.firstscreen_icon_dir == null || wasAppInfo.firstscreen_icon_dir == "undefined" || wasAppInfo.firstscreen_icon_dir == "null") {
				Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateIconData] firstscreen_icon_dir is undefined! return false");
				return false;
			} else {
				Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateIconData] firstscreen_icon_dir is ok! return true");
				
				targetAppData.icon = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_LAUNCHER_NORMAL_SIZE); // TODO [WAS_IMAGE] 
				targetAppData.downIcon = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_ACCELERATOR_NORMAL_SIZE); // TODO [WAS_IMAGE] 
				
				targetAppData.launcherNormalIcon = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_LAUNCHER_NORMAL_SIZE); // TODO [WAS_IMAGE] 
				targetAppData.launcherFocusedIcon = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_LAUNCHER_FOCUSED_SIZE); // TODO [WAS_IMAGE] 
				targetAppData.acceleratorNormalIcon = exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_ACCELERATOR_NORMAL_SIZE); // TODO [WAS_IMAGE]
				
				return true;
			}
		},
		_updateLauncherIcon : function() {
			Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [_updateLauncherIcon] start _updateLauncherIcon ");
			for(var i = 0; i < appList.size(); i++) {
				var targetAppData = appList.data[i];
				if(targetAppData && (targetAppData.appType == "web_app" || targetAppData.appType == "game_app")) {
					Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateLauncherIcon] Hi, checking "+targetAppData.name+" / appId : "+targetAppData.appId);
					var wasAppInfo = voltapi.WAS.getAppInfo(targetAppData.appId);
					
					if(wasAppInfo == -1 || wasAppInfo == -3) {
						Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [_updateLauncherIcon] WAS getAppInfo -3 or -1, return");
						return;
					}
					
					if(this._checkHttpIconPath(targetAppData) == true) {
						// only update data
						Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateLauncherIcon] http icon, only update data");
						var updateResult = this._updateIconData(targetAppData, wasAppInfo);
						if(updateResult == false) {
							Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateLauncherIcon] updateResult is false, continue!");
							continue;
						}
					} else {
						Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateLauncherIcon] update data and UI");
						// update data
						var updateResult = this._updateIconData(targetAppData, wasAppInfo);
						// update UI
						if(updateResult == true) {
							if(typeof(launcherIconUpdateFunc) == "function") {
								launcherIconUpdateFunc(targetAppData.appId, targetAppData.launcherNormalIcon, targetAppData.launcherFocusedIcon);
							}
						} else {
							Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateLauncherIcon] updateResult is false, continue!");
							continue;
						}
					}
				}
			}
		},
		_updateAcceleratorIcon : function() {
			var appsAppData = appList.getByAppId("org.volt.apps");
			var gamesAppData = appList.getByAppId("org.volt.games");
			this._updateAcceleratorIconCommon(appsAppData);
			this._updateAcceleratorIconCommon(gamesAppData);
		},
		_updateAcceleratorIconCommon : function(appsAppData) {
			if(appsAppData && appsAppData.hasAccelerators()) {
				var appId = appsAppData.appId;
				Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateAcceleratorIconCommon] start _updateAcceleratorIconCommon "+appId);
				var sectionCount = appsAppData.getAcceleratorCount();
				Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [_updateAcceleratorIconCommon] "+appId+" Accelerator sectionCount : "+sectionCount);
				for(var i = 0; i < sectionCount; i++){
					var dataCount = appsAppData.getAcceleratorSectionDataCount(i);
					var accId = appsAppData.accelerators[i].accId;
					Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [_updateAcceleratorIconCommon] "+appId+" Accelerator dataCount : "+dataCount+" / accId : "+accId);
					if(dataCount > 0) {
						var acceleAppData = appsAppData.accelerators[i].appDatas;
						if(acceleAppData) {
							var acceleAppDataCnt = acceleAppData.length;
							for(var j = 0; j < acceleAppDataCnt; j++) {
								var targetAppData = acceleAppData[j];
								
								Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateAcceleratorIconCommon] Hi, "+appId+" accle checking "+targetAppData.name+" / appId : "+targetAppData.appId);
								var wasAppInfo = voltapi.WAS.getAppInfo(targetAppData.appId);
								
								if(wasAppInfo == -1 || wasAppInfo == -3) {
									Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateAcceleratorIconCommon] WAS getAppInfo -3 or -1, continue "+j);
									continue;
								}
								
								if(this._checkHttpIconPath(targetAppData) == true) {
									// only update data
									Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateAcceleratorIconCommon] http icon, only update data");
									var updateResult = this._updateIconData(targetAppData, wasAppInfo);
									if(updateResult == false) {
										Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateAcceleratorIconCommon] updateResult is false, continue");
										continue;
									}
								} else {
									Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateLauncherIcon] update data and UI");
									// update data
									var updateResult = this._updateIconData(targetAppData, wasAppInfo);
									
									if(updateResult == true) {
										// update UI
										var launcherAppData = appList.getByAppId(appId);
										var accJSIdx = launcherAppData.getJSAcceleratorItemIndex(targetAppData.appId);
										var accListIdx = launcherAppData.getNativeAcceleratorListIndex(accJSIdx); 
										var accItemIdx = launcherAppData.getNativeAcceleratorItemIndex(accJSIdx); 
										Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [_updateAcceleratorIconCommon] ----- accJSIdx : "+accJSIdx+" / accListIdx : "+accListIdx+" / accItemIdx : "+accItemIdx+" / accItemName: "+targetAppData.name);

										// param : (acceleratorId, listIndex, itemIndex, uri) 
										if(typeof(acceleratorIconUpdateFunc) == "function") {
											//acceleratorIconUpdateFunc(appId, Number(accListIdx), Number(accItemIdx), targetAppData.acceleratorNormalIcon);
										}
										Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [_updateAcceleratorIconCommon] ##### type : "+typeof(acceleratorZoomIconUpdateFunc));
										if(typeof(acceleratorZoomIconUpdateFunc) == "function") {
											Log.d("[EDEN] [DAO.js] [iconUpdateMgr] [_updateAcceleratorIconCommon] ##### call registAcceleratorZoomIconUpdateFunc");
											acceleratorZoomIconUpdateFunc(appId, Number(accListIdx), Number(accItemIdx), 'zoomImage', targetAppData.acceleratorNormalIcon);
										}
									} else {
										Log.e("[EDEN] [DAO.js] [iconUpdateMgr] [_updateAcceleratorIconCommon] updateResult is false, continue");
										continue;
									}
								}
							}
						}
					}
				}
			}
		},
		_checkHttpIconPath : function(targetAppData) { // only update data
			if(targetAppData) {
				var iconIndexOf = -1;
				var downIconIndexOf = -1;
				var launcherNormalIndexOf = -1;
				var launcherFocusedIndexOf = -1;
				var acceleratorNormalIndexOf = -1;
				if(typeof(targetAppData.icon) == "string") {
					iconIndexOf = targetAppData.icon.indexOf("http");
				}
				if(typeof(targetAppData.downIcon) == "string") {
					downIconIndexOf = targetAppData.downIcon.indexOf("http");
				}
				if(typeof(targetAppData.launcherNormalIcon) == "string") {
					launcherNormalIndexOf = targetAppData.launcherNormalIcon.indexOf("http");
				}
				if(typeof(targetAppData.launcherFocusedIcon) == "string") {
					iconIndexOf = targetAppData.icon.indexOf("http");
				}
				if(typeof(targetAppData.acceleratorNormalIcon) == "string") {
					acceleratorNormalIndexOf = targetAppData.acceleratorNormalIcon.indexOf("http");
				}
				
				Log.e("[EDEN[ [DAO.js] [iconUpdateMgr] [_checkHttpIconPath] name : "+targetAppData.name+" / appId :  "+targetAppData.appId+" / iconIndexOf : "+iconIndexOf+" / downIconIndexOf : "+downIconIndexOf+" / launcherNormalIndexOf : "+launcherNormalIndexOf+" / launcherFocusedIndexOf : "+launcherFocusedIndexOf+" / acceleratorNormalIndexOf :"+acceleratorNormalIndexOf);
				
				if(iconIndexOf > -1 || downIconIndexOf > -1 || downIconIndexOf > -1 || launcherFocusedIndexOf > -1 || acceleratorNormalIndexOf > -1) {
					return true;
				}
				return false;
			}
		},
		getWasIcon : function(wasAppInfo, type) {
			if(wasAppInfo && (wasAppInfo.firstscreen_icon_dir == undefined || wasAppInfo.firstscreen_icon_dir == "" || wasAppInfo.firstscreen_icon_dir == null || wasAppInfo.firstscreen_icon_dir == "undefined" || wasAppInfo.firstscreen_icon_dir == "null")) {
				Log.e("[EDEN[ [DAO.js] [iconUpdateMgr] [getWasIcon] firstscreen_icon_dir is undefined, return old path");
				return wasAppInfo.app_firstscreen_icon_path;
			} else {
				if(type == "167x94.png" || type == "217x122.png" || type == "250x250.png") {
					return wasAppInfo.firstscreen_icon_dir + type;
				} else {
					Log.e("[EDEN[ [DAO.js] [iconUpdateMgr] [getWasIcon] type is wrong, return old path");
					return wasAppInfo.app_firstscreen_icon_path;
				}
			}
		},
	}
}());

exports.usbAppMgr = (function() {
	var removeLauncherItemFunc = null;
	
	return {
		setRemoveLauncherItemFunc : function(func) {
			if(removeLauncherItemFunc == null && typeof(func) == "function") {
				removeLauncherItemFunc = func;
			}
		},
		checkRemovableUSBApp : function() { // try catch
			var returnObj = {
					lastToastMsgTitle : false,
					isFocusedRemovableApp : false,
			};
			try {
				var checkFocus = false;
				var currentAppName = "";
				//Log.e("[EDEN] [DAO.js] [usbAppMgr] [checkRemovableUSBApp] ----- typeof(exports.removeMgr.getStateFunc) : "+typeof(exports.removeMgr.getGetStateFunc()));
				if(typeof(exports.removeMgr.getGetStateFunc()) == "function") {
					checkFocus = true;
					var currentState = exports.removeMgr.getGetStateFunc()();
					var currentIdx = currentState.getLauncherIndex();
					var currentAppData = appList.get(currentIdx);
					currentAppName = currentAppData.name
					//Log.e("[EDEN] [DAO.js] [usbAppMgr] [checkRemovableUSBApp] ----- checkFocus : "+checkFocus+" / currentIdx : "+currentIdx+" / currentAppData : "+currentAppData+" / currentAppName : "+currentAppName);
				}
				
				var appListLength = appList.size();
				for(var i = 0; i < appListLength; i++) {
					var appType = appList.data[i].appType;
					if(appType == "web_app" || appType == "game_app") {
						var isUsbApp = this._checkUSBApp(appList.data[i].appId);
						Log.e("[EDEN] [DAO.js] [usbAppMgr] [checkRemovableUSBApp] <"+i+"> name : "+appList.data[i].name+" / isUsbApp ? "+isUsbApp);
						if(isUsbApp == true) {
//						if(lastToastMsgTitle == false) {
							returnObj.lastToastMsgTitle = appList.data[i].name;
							//Log.e("[EDEN] [DAO.js] [usbAppMgr] [checkRemovableUSBApp] ----- checkFocus : "+checkFocus+" / currentAppName : "+currentAppName+" / returnObj.lastToastMsgTitle : "+returnObj.lastToastMsgTitle);
							if(checkFocus == true) {
								if(currentAppName == returnObj.lastToastMsgTitle) {
									returnObj.isFocusedRemovableApp = true;
								}
							}
//						} else {
//							lastToastMsgTitle = lastToastMsgTitle+", "+appList.data[i].name;
//						}
							this._removeLauncherTileFromLauncher(appList.data[i]);
							i--;
							appListLength = appList.size();
						}
					}
				}
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [usbAppMgr] [checkRemovableUSBApp] ON_JS_ERROR "+e);
			}
			return returnObj;
		},
		_checkUSBApp : function(appId) {
			var isUsbApp = false;  
			if(voltapi.WAS.isOpened() == true) {
				isUsbApp = voltapi.WAS.checkUsbApp(appId);
				isUsbApp = (isUsbApp == 0) ? false : true; 
			}
			Log.e("[EDEN] [DAO.js] [usbAppMgr] [checkUSBApp] "+appId+" isUsbApp ? "+isUsbApp);
			return isUsbApp;
		},
		_removeLauncherTileFromLauncher : function(app) {
			var appId = app.appId;
			var name = app.name;
			Log.e("[EDEN] [DAO.js] [usbAppMgr] [removeLauncherTileFromLauncher] USB APP >>> Request remove appId : "+appId+" / name : "+name);
			
			// Native app tile
			if(typeof(removeLauncherItemFunc) == "function") {
				var nativeListIndex = appList.getNativeLauncherListIndex();
				var nativeItemIndex = appList.getNativeLauncherItemIndex(nativeListIndex, appId);
				removeLauncherItemFunc(nativeListIndex, nativeItemIndex);
				Log.d("[EDEN] [DAO.js] [usbAppMgr] [removeLauncherTileFromLauncher] Remove Native Launcher Tile! appId : "+appId+" / nativeListIndex : "+nativeListIndex+" / nativeItemIndex : "+nativeItemIndex);
				
				Vconf.setString("db/eden/notifyChangedLauncher", appId);
				Log.e("[EDEN][DAO][usbAppMgr][removeLauncherTileFromLauncher][notifyChangedLauncher] vconf set string db/eden/notifyChangedLauncher : "+ appId);
				
				// save launcher data
				exports.localAppData.save();
			}
			
			// JS app data
			var jsRemoveResult = appList.removeByAppId(appId);
			Log.d("[EDEN] [DAO.js] [usbAppMgr] [removeLauncherTileFromLauncher] Remove JS AppList Data ! jsRemoveResult : "+jsRemoveResult);
		},
		showToastMsg : function(lastToastMsgTitle) {
			var removeSuccessMsg = SIDMgr.getSIDText("TV_SID_EDEN_MIX_TILE_REMOVED");
			removeSuccessMsg = removeSuccessMsg.replace("<<A>>", lastToastMsgTitle);
			toastMessage.show(removeSuccessMsg);
			Log.e("[EDEN] [DAO.js] [usbAppMgr] [showToastMsg] removeSuccessMsg : "+removeSuccessMsg);
		},
	};
}());

exports.removeMgr = (function() {
	var getStateFunc = null;
	var removeLauncherOkCallbackFunc = null;
	var removeAcceleratorOkCallbackFunc = null;
	var getCurrentAcceleratorIndexFunc = null;
	var launcherChangeStateFunc = null;
    var launcherChangeForFandangoFunc = null;
	
	return {
		getGetStateFunc : function() {
			return getStateFunc;
		},
		setGetStateFunc : function(func) {
			if(getStateFunc == null && typeof(func) == "function") {
				getStateFunc = func;
			}
		},
		setLauncherChangeState : function(func) {
			if(launcherChangeStateFunc == null && typeof(func) == "function") {
				launcherChangeStateFunc = func;
			}
		},
		setLauncherChangeStateForFandango: function(func){
            if(launcherChangeForFandangoFunc == null && typeof(func) == "function") {
				launcherChangeForFandangoFunc = func;
			}
		},
		setGetCurrentAcceleratorIndex : function(func) {
			if(getCurrentAcceleratorIndexFunc == null && typeof(func) == "function") {
				getCurrentAcceleratorIndexFunc = func;
			}
		},
		setRemoveLauncherOkCallbackFunc : function(func) {
			if(removeLauncherOkCallbackFunc == null && typeof(func) == "function") {
				removeLauncherOkCallbackFunc = func;
			}
		},
		setRemoveAcceleratorOkCallbackFunc : function(func) {
			if(removeAcceleratorOkCallbackFunc == null && typeof(func) == "function") {
				removeAcceleratorOkCallbackFunc = func;
			}
		},
		getCurrentStateName : function() {
			var currentName = "";
			try {
				if(typeof(getStateFunc) == "function") {
					currentName = getStateFunc().name;
					if(currentName == "accelerator_state") {
						currentName = "ACCELERATOR";
					} else if(currentName == "launcher_state") {
						currentName = "LAUNCHER";
					}
				}
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [removeMgr] [getCurrentStateName] ON_JS_ERROR : "+e);
			}
			Log.e("[EDEN] [DAO.js] [removeMgr] [getCurrentStateName] currentName : "+currentName);
			return currentName;
		},
		getCurrentAcceleratorIndex : function() {
			try {
				if(typeof(getCurrentAcceleratorIndexFunc) == "function") {
					var result = getCurrentAcceleratorIndexFunc();
					Log.e("[EDEN] [DAO.js] [removeMgr] [getCurrentStateName] getCurrentAcceleratorIndexFunc : "+result);
					return result;
				}
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [removeMgr] [getCurrentAcceleratorIndex] ON_JS_ERROR : "+e);
			}
		},
		doRemoveLauncherOkCallbackFunc : function(targetApp, isWasUninstall) {
			if(typeof(removeLauncherOkCallbackFunc) == "function") {
				removeLauncherOkCallbackFunc(targetApp, isWasUninstall);
				this._callUninstallWASAPI(targetApp.appId);
			}
		},
        doRemoveFandangoAccOkCallbackFunc:function(targetApp, accelerator_index, isPxdbApp, launcherIndex) {
            try {
                if(typeof(launcherChangeStateFunc) == "function") {
                    Log.e("[EDEN] [DAO.js] [doRemoveFandangoAccOkCallbackFunc] change state to launcher before,targetApp.appId:" + targetApp.appId);
					launcherChangeForFandangoFunc(launcherIndex, 'accelerator_ONRESET', accelerator_index);
                    this._callUninstallWASAPI(targetApp.appId);
                           
				}
            } catch(e) {
					Log.e("[EDEN] [DAO.js] [removeMgr] [doRemoveFandangoAccOkCallbackFunc] ON_JS_ERROR : "+e);
			}
		},
		doRemoveAcceleratorOkCallbackFunc : function(targetApp, accelerator_index, isPxdbApp, launcherIndex) {
			if(typeof(removeAcceleratorOkCallbackFunc) == "function") {
				try {
					if(isPxdbApp == true) {
						if(typeof(launcherChangeStateFunc) == "function") {
							launcherChangeStateFunc(launcherIndex, 'accelerator_ONRESET', accelerator_index);
							this.doRemoveLauncherOkCallbackFunc(targetApp, true);
						}
					} else {
						var launcherAppId = "org.volt.apps";
						if(targetApp.appTye == "game_app") {
							launcherAppId = "org.volt.games";
						}
						var launcherAppData = appList.getByAppId(launcherAppId);
						removeAcceleratorOkCallbackFunc(launcherAppData, targetApp, accelerator_index, true);
						this._callUninstallWASAPI(targetApp.appId);
						exports.localAppData.save();
						exports.serverAppData.save();
					}
				} catch(e) {
					Log.e("[EDEN] [DAO.js] [removeMgr] [doRemoveAcceleratorOkCallbackFunc] ON_JS_ERROR : "+e);
				}
			}
		},
		_callUninstallWASAPI : function(appId) {
			try {
				if(voltapi.WAS.isOpened() == true) {
					var appType = voltapi.WAS.WAS_APP_ID_TYPE_ID;
					var result = voltapi.WAS.unInstallApp(appId, appType);
					Log.e("[EDEN] [DAO.js] [removeMgr] [_callUninstallWASAPI] <"+appId+" / "+appType+"> unInstallApp result : "+result);
				}
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [removeMgr] [_callUninstallWASAPI] ON_JS_ERROR : "+e);
			}
		},
	};
}());

exports.viewingMgr = (function() {
	var ICON_PATH = "/usr/apps/org.volt.firstscreen/bin/src_original/resource/icon/Terms_n.png";
	var localIsAgree = true;
	
	return {
		setLocalIsAgree : function(val) {
			Log.e("[EDEN] [DAO.js] [viewingMgr] [setLocalIsAgree] before : "+localIsAgree+" / new :"+val);
			localIsAgree = val;
		},
		getLocalIsAgree : function() {
			Log.e("[EDEN] [DAO.js] [viewingMgr] [getLocalIsAgree] return val : "+localIsAgree);
			return localIsAgree;
		},
		isAvaliable: function(func) {
			var isAvaliable = ex.Viewing.isAvaliable();
			Log.e("[EDEN] [DAO.js] [viewingMgr] isAvaliable : "+isAvaliable+" / typeof : "+typeof(isAvaliable));
			return isAvaliable;
		},
		isAgree: function(func) {
			var isAgree = ex.Viewing.isAgree();
			Log.e("[EDEN] [DAO.js] [viewingMgr] isAgree : "+isAgree+" / typeof : "+typeof(isAgree));
			return isAgree;
		},
		isNeededViewingAccel : function() {
			var isAgreeDisclaimer = (Vconf.getInteger("db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree") === 0 ? false : true);
			var isAvaliable = this.isAvaliable();
			var isAgree = this.isAgree();
			if(isAvaliable == true && isAgree == false && isAgreeDisclaimer) {
				Log.e("[EDEN] [DAO.js] [viewingMgr] [isNeededViewingAccel] NEED viewing accel ! ");
				return true;
			} else {
				Log.e("[EDEN] [DAO.js] [viewingMgr] [isNeededViewingAccel] DO NOT NEED viewing accel ! isAvaliable : "+isAvaliable+" / isAgreeDisclaimer : "+isAgreeDisclaimer+" / isAgree : "+isAgree);
				return false;
			}
		},
		setChangedAgreeCallback: function(func) {
			Log.e("[EDEN] [DAO.js] [viewingMgr] setChangedAgreeCallback ! "+typeof(func));
			if(typeof(func) == "function") {
				ex.Viewing.setChangedAgreeCallback(func);
			}
		},
		_getViewingAccelerator: function(launcherId) {
			var appDataArr = [new AppData({
				id : "viewing",
				name : "Terms & Policy Setup",
				title : "EdenViewingTile_"+launcherId,
				appId : "EdenViewingTile_"+launcherId,
				appType : "viewing",
				launcherNormalIcon : ICON_PATH,
				launcherFocusedIcon : ICON_PATH,
				acceleratorNormalIcon : ICON_PATH,
				launcherType : "launcher",
				nameSID : "TV_SID_EDEN_TERMS_AND_POLISH_SETUP"
			})];
			
			var viewingAccel = new AcceleratorData("", appDataArr, { w : 210, h : 250 }, 'VIEWING');
			Log.e("[EDEN] [DAO.js] [viewingMgr] [getViewingTileAppData] launcherId : "+launcherId+" / appDataArr.legnth : "+appDataArr.length);
			return viewingAccel;
		},
		addViewingAccelToLauncherAccel : function(launcherAppData) {
			try {
				var isExistViewingAccel = launcherAppData.hasViewingAccel();
				if(isExistViewingAccel == false) {
					Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToLauncherAccel] launcherId : "+launcherAppData.appId+" / CALL addAccelerator!");
					launcherAppData.addAccelerator(0, this._getViewingAccelerator(launcherAppData.appId));
					if(launcherAppData.appType == "web_app" || launcherAppData.appType == "game_app") {
						Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToLauncherAccel] CALL addAcceleratorForOriginalAcels ! ");
						launcherAppData.addAcceleratorForOriginalAcels(0, this._getViewingAccelerator(launcherAppData.appId));
					}
				} else {
					Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToLauncherAccel] launcherId : "+launcherAppData.appId+" / nothing ! already include viewing accel");
				}
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToLauncherAccel] ON_JS_ERROR : "+e);
			}
		},
		addViewingAccelToAccArray : function(launcherAppData, accArray) {
			try {
				if(launcherAppData) {
					var appId = "";
					if(typeof(launcherAppData) == "string") {
						appId = launcherAppData;
					} else {
						appId = launcherAppData.appId;
					}
					Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToAccArray] launcherId : "+appId+" / CALL addAccelerator! !!!!! typeof(launcherAppData)  : "+typeof(launcherAppData) );
					accArray.unshift(this._getViewingAccelerator(appId));
				}
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToAccArray] ON_JS_ERROR : "+e);
			}
		},
		removeViewingAccelToLauncherAccel : function(launcherAppData) {
			try {
				var isExistViewingAccel = launcherAppData.hasViewingAccel();
				if(isExistViewingAccel == true) {
					Log.e("[EDEN] [DAO.js] [viewingMgr] [removeViewingAccelToLauncherAccel] launcherId : "+launcherAppData.appId+" / CALL removeSectionByAccId!");
					launcherAppData.removeSectionByAccId("VIEWING");
					if(launcherAppData.appType == "web_app" || launcherAppData.appType == "game_app") {
						Log.e("[EDEN] [DAO.js] [viewingMgr] [removeViewingAccelToLauncherAccel] CALL removeSectionByAccIdForOriginalAcels ! ");
						launcherAppData.removeSectionByAccIdForOriginalAcels("VIEWING");
					}
				} else {
					Log.e("[EDEN] [DAO.js] [viewingMgr] [removeViewingAccelToLauncherAccel] launcherId : "+launcherAppData.appId+" / nothing ! already removed viewing accel");
				}
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [viewingMgr] [removeViewingAccelToLauncherAccel] ON_JS_ERROR "+e);
			}
		},
		isExistViewingAccel : function(launcherAppData) {
			try {
				if(launcherAppData) {
					var appId = launcherAppData.appId;
					var result = launcherAppData.hasViewingAccel();
					Log.e("[EDEN] [DAO.js] [viewingMgr] [isExistViewingAccel] appId has viewing accel ? "+result);
				}
				return result;
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [viewingMgr] [isExistViewingAccel] ON_JS_ERROR : "+e);
				return true;
			}
		},
		addViewingAccelToNoDefaltAcceleLauncherTile : function(callbackFunc) {
			try {
				if(this.isNeededViewingAccel() == false) return;
				
				for(var i = 0; i < appList.size(); i++) {
					var appData = appList.data[i];
					var appType = appData.appType;
					var appId = appData.appId;
					
//					Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToNoDefaltAcceleLauncherTile] name : "+appData.name+" / appType : "+appType+" / appId : "+appId);
					
					if(appType == "web_app" || appType == "game_app" ||  appId == "org.volt.search-all" || appId == "org.tizen.browser") {
						var hasAccel = appData.hasAcceleratorsSection();
//						Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToNoDefaltAcceleLauncherTile] hasAccel : "+hasAccel);
						if(hasAccel== false) {
							this.addViewingAccelToLauncherAccel(appData); // only js data
							if(typeof(callbackFunc) == "function") {
								Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToNoDefaltAcceleLauncherTile] addViewingAccelToLauncherAccel AND callbackFunc! appId : "+appId);
								callbackFunc(appId);
							}
						}
					}
				}
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToNoDefaltAcceleLauncherTile] ON_JS_ERROR :"+e);
			}
		},
		checkLiveTvAccelerator : function(successCallback) {
			var resultObj = {"livetv" : false, "stb" : false};
			try {
				var liveTvAppData = appList.getById("SOURCE-0-LAUNCHER");
				var stbAppData = appList.getById("STB");
				Log.e("[EDEN] [DAO.js] [viewingMgr] [checkLiveTvAccelerator] liveTvAppData : "+liveTvAppData+" / stbAppData : "+stbAppData);
				
				
				if(liveTvAppData) {
					var hasViewing = liveTvAppData.hasViewingAccel();
					var setupAppData = liveTvAppData.getAcceleratorItemById("SETUP");
					Log.e("[EDEN] [DAO.js] [viewingMgr] [checkLiveTvAccelerator] <LIVE TV> hasViewing : "+hasViewing+" / setupAppData : "+setupAppData+" / call addViewingAccelToLiveTv !");
					if(setupAppData == false) {
						this.addViewingAccelToLiveTv(liveTvAppData, successCallback);
						resultObj.livetv = true;
					}
				}
				
				if(stbAppData) {
					var hasViewing = stbAppData.hasViewingAccel();
					var setupAppData = stbAppData.getAcceleratorItemById("SETUP");
					Log.e("[EDEN] [DAO.js] [viewingMgr] [checkLiveTvAccelerator] <STB> hasViewing : "+hasViewing+" / setupAppData : "+setupAppData+" / call addViewingAccelToLiveTv !");
					if(setupAppData == false) {
						this.addViewingAccelToLiveTv(stbAppData, successCallback);
						resultObj.stb = true;
					}
				}
				
				Log.e("[EDEN] [DAO.js] [viewingMgr] [checkLiveTvAccelerator] <RESULT> : "+JSON.stringify(resultObj));
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [viewingMgr] [checkLiveTvAccelerator] ON_JS_ERROR :"+e);
			}
			return resultObj;
		},
		addViewingAccelToLiveTv : function(appData, successCallback) {
			var isNeededViewingAccel = false;
			try {
				if(appData) {
					var appId = appData.appId;
					isNeededViewingAccel = this.isNeededViewingAccel();
					Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToLiveTv]  isNeededViewingAccel : "+isNeededViewingAccel+" / appId : "+appId);
					if(isNeededViewingAccel == true) {
						Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToLiveTv]  appId : "+appId+" / isNeededViewingAccel TRUE!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!");
						this.addViewingAccelToLauncherAccel(appData);
						if(typeof(successCallback) == "function") {
							Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToLiveTv]  --------- do successCallback !!"+appId);
							successCallback(appId);
						}
					}
				}
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [viewingMgr] [addViewingAccelToLiveTv]  ON_JS_ERROR : "+e);
			}
		},
	};
}());

exports.storeModeMgr = (function() {
	var isStoreMode = false;
	var wasInitFunc = null;
	
	return {
		setWasInitFunc : function(func) {
			Log.e("[EDEN] [DAO.js] [storeModeMgr] setWasInitFunc func : "+typeof(func)+" / wasInitFunc : "+wasInitFunc);
			if(typeof(func) == "function" && wasInitFunc == null) {
				wasInitFunc = func;
			}
		},
		doWasInitFunc : function() {
			if(typeof(wasInitFunc) == "function" && wasInitFunc !== null) {
				Log.e("[EDEN] [DAO.js] [storeModeMgr] DO WasInitFunc !");
				wasInitFunc();
				wasInitFunc = null;
			}
		},
		getIsStoreMode: function() {
			var resultUseMode = Vconf.getInteger("db/menu/support/use_mode");
			var isAgreeDisclaimer = (Vconf.getInteger("db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree") === 0 ? false : true);
			Log.e("[EDEN] [DAO.js] [storeModeMgr] getIsStoreMode : "+resultUseMode+" / isAgreeDisclaimer : "+isAgreeDisclaimer);
			if(resultUseMode == 1 && isAgreeDisclaimer == false) {
				isStoreMode = true;
				return isStoreMode;
			}
			isStoreMode = false;
			return isStoreMode;
		},
		addToAppsAccelerator: function(appId, callback) {
			try {
				var appsAppData = appList.getByAppId("org.volt.apps");
				Log.e("[EDEN] [DAO.js] [storeModeMgr] appsAppData : "+appsAppData+" / installedAppId : "+appId);
				Log.e("[EDEN] [DAO.js] [storeModeMgr] voltapi.WAS.isOpened() : "+voltapi.WAS.isOpened());
				
				if(appsAppData) {
					if(voltapi.WAS.isOpened() == false) {
						this.doWasInitFunc();
					}
					Log.e("[EDEN] [DAO.js] [storeModeMgr] <after> voltapi.WAS.isOpened() : "+voltapi.WAS.isOpened());
					var wasAppInfo =  voltapi.WAS.getAppInfo(appId);
					Log.e("[EDEN] [DAO.js] [storeModeMgr] -- wasAppInfo : "+wasAppInfo);
					if(wasAppInfo != -3 && wasAppInfo != -1) {
//						for(var i in wasAppInfo) {
//							Log.e("[EDEN] [DAO.js] [storeModeMgr] ---- wasAppInfo["+i+"] : "+wasAppInfo[i]);
//						}
						Log.e("[EDEN] [DAO.js] [storeModeMgr] ============================= title : "+wasAppInfo.app_title+" / installed_source_type : "+wasAppInfo.installed_source_type);
						if(wasAppInfo.installed_source_type == 3) {
							var appsAcc = appsAppData.accelerators;
//							Log.e("[EDEN] [DAO.js] [storeModeMgr] ---------- appsAcc : "+appsAcc+" / length : "+((appsAcc != null) ? appsAcc.length : null)); // TODO remove
							var storeModeAccAppData = this._getStoreModeAccAppData(wasAppInfo);
							Log.e("[EDEN] [DAO.js] [storeModeMgr] ---------- storeModeAccAppData : "+storeModeAccAppData);
							var addResult = this._addToRecommendedAccel(storeModeAccAppData);
							Log.e("[EDEN] [DAO.js] [storeModeMgr] >>>>>> _addToRecommendedAccel addResult : "+addResult+" / typeof(callback) : "+typeof(callback));
							if(addResult == true && typeof(callback) == "function") {
								Log.e("[EDEN] [DAO.js] [storeModeMgr] >>>>>DO CALLBACK ! ");
								callback("org.volt.apps");
							}
						}
					}
				}
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [storeModeMgr] >>>>>> _addToRecommendedAccel ON_JS_ERROR : "+e);
			}
		},
		_getStoreModeAccAppData : function(wasAppInfo) {
			Log.e("[EDEN] [DAO.js] [storeModeMgr] [_getStoreModeAccAppData] app_id : "+wasAppInfo.app_id+" / app_title : "+wasAppInfo.app_title);
			var installedApp = new AppData({
				id : wasAppInfo.app_id,
				name : wasAppInfo.app_title,
				title : wasAppInfo.app_title,
				appId : wasAppInfo.app_id,
				appType : "web_app",
				accelerators : null,
				launcherNormalIcon : exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_LAUNCHER_NORMAL_SIZE), // TODO [WAS_IMAGE] Launcher에 노출될 normal 이미지(167x94)
				launcherFocusedIcon : exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_LAUNCHER_FOCUSED_SIZE), // TODO [WAS_IMAGE] Launcher에 노출될 focused 이미지(217x122)
				acceleratorNormalIcon : exports.iconUpdateMgr.getWasIcon(wasAppInfo, Config.WAS_ACCELERATOR_NORMAL_SIZE), // TODO [WAS_IMAGE] Accelerator에 노출될 이미지(250x250)
				launcherType : 'launcher',
				appTizenId : wasAppInfo.app_tizen_id,
			});
			return installedApp;
		},
		_addToRecommendedAccel : function(appData) {
			try {
				var launcherAppId = "org.volt.apps";
				Log.e("[EDEN] [DAO.js] [storeModeMgr] [_addToRecommendedAccel] type : "+typeof(appData)+" / data : "+appData.print());
				
				var recommendedIndex = null;
				if(appList.containsByAppId(launcherAppId) == false) {
					Log.e("[EDEN] [DAO.js] [storeModeMgr] [_addToRecommendedAccel] there is no APPS in launcher ! return !");
					return false;
				}
				var target = appList.getByAppId(launcherAppId);
				
				var checkFlag = false;
				for (var i in target.accelerators) {
					for(var j in target.accelerators[i].appDatas) {
						if(target.accelerators[i].appDatas[j].appId == appData.appId || target.accelerators[i].appDatas[j].appTizenId == appData.appId) {
							target.accelerators[i].appDatas.splice(j, 1);
							checkFlag = true;
							Log.d("[EDEN] [DAO.js] [storeModeMgr] [_addToRecommendedAccel] duplication! remove "+ appData.name);
							break;
						}
					}
					if(checkFlag == true) { break; }
				}
				for (var i in target.accelerators) {
					if(target.accelerators[i].accId == 'SERVER'){
						recommendedIndex = i;
					}
				}
				
				var accTitle = "Recommended Apps";
				var accTitleSID = "TV_SID_EDEN_RECOMMENDED_APPS";

				if(recommendedIndex == null){
					Log.d("[EDEN] [DAO.js] [storeModeMgr] [_addToRecommendedAccel] not exist accelerator ! make new recommended accel !");
					target.accelerators = [ new AcceleratorData(accTitle, [ appData ], { w : 250, h : 250 }, 'STORE', accTitleSID) ];
					return true;
				}
				for (var i in target.accelerators[recommendedIndex].appDatas) {
					if (target.accelerators[recommendedIndex].appDatas[i].appId == appData.appId) {
						Log.d("[EDEN] [DAO.js] [storeModeMgr] [_addToRecommendedAccel] already exist appData, remove !");
						target.accelerators[recommendedIndex].appDatas.splice(i, 1);
					}
				}
				target.accelerators[recommendedIndex].appDatas.unshift(appData);
				return true;
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [storeModeMgr] [_addToRecommendedAccel] ON_JS_ERROR : "+e);
				return false;
			}
		},
		removeAppsAccelerator : function(appData, callback) {
			try {
				if(appData) {
					var appsAccel = appData.accelerators;
					Log.e("[EDEN] [DAO.js] [storeModeMgr] [removeAppsAccelerator] <before> appsAccel : "+appsAccel);
					appData.accelerators = null;
					Log.e("[EDEN] [DAO.js] [storeModeMgr [removeAppsAccelerator] <after> appsAccel : "+appsAccel);
					if(typeof(callback) == "function") {
						Log.e("[EDEN] [DAO.js] [storeModeMgr] [removeAppsAccelerator] >>>>>DO CALLBACK ! ");
						callback("org.volt.apps");
					}
				}
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [storeModeMgr] [removeAppsAccelerator] ON_JS_ERROR : "+e);
				return false;
			}
		},
		uninstallStoreApp : function(appData) {
			try {
				var appId = appData.appId;
				if(voltapi.WAS.isOpened() == false) {
					this.doWasInitFunc();
				}
				var appType = voltapi.WAS.WAS_APP_ID_TYPE_ID;
				var result = voltapi.WAS.unInstallApp(appId, appType);
				result = ((result == voltapi.WAS.WAS_TRUE) ? true : false);
				Log.e("[EDEN] [DAO.js] [storeModeMgr] [uninstallStoreApp] <"+appId+" / "+appType+"> unInstallApp result : "+result);
				return result;
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [storeModeMgr] [uninstallStoreApp] ON_JS_ERROR : "+e);
				return false;
			}
		},
		getStoreModeAppList : function() {
			var resultArray = [];
			try {
				Log.e("[EDEN] [DAO.js] [storeModeMgr] [getStoreModeAppList] [0] voltapi.WAS.isOpened() : "+voltapi.WAS.isOpened());
				if(voltapi.WAS.isOpened() == false) {
					this.doWasInitFunc();
				}
			
				var getApplistData = voltapi.WAS.getAppList(voltapi.WAS.WAS_APPS_TYPE_ALL, voltapi.WAS.WAS_APP_INFO_PREMIUM_GAME_ALL, voltapi.WAS.WAS_APP_INFO_FEATURED_ALL , voltapi.WAS.WAS_APP_VIEWMODE_CUSTOM, 0, 0);
			
				Log.e("[EDEN] [DAO.js] [storeModeMgr] [getStoreModeAppList] [1] voltapi.WAS.getAppList : "+getApplistData);
				if(getApplistData != -1) {
					for(var i in getApplistData) {
						Log.e("[EDEN] [DAO.js] [storeModeMgr] [getStoreModeAppList] appListData : "+JSON.stringify(getApplistData[i]));
						if(getApplistData[i].installed_source_type !== undefined && getApplistData[i].installed_source_type !== null && getApplistData[i].installed_source_type === 3) {
							var attr = getApplistData[i];
							Log.e("[EDEN] [DAO.js] [storeModeMgr] [getStoreModeAppList] ----- source type 333 >>: "+JSON.stringify(attr));
							resultArray.push(attr);
						}
					}
				}
				 Log.e("[EDEN] [DAO.js] [storeModeMgr] [getStoreModeAppList] resultArray length >> : "+resultArray.length);
				 return resultArray;
			} catch(e) {
				Log.e("[EDEN] [DAO.js] [storeModeMgr] [getStoreModeAppList] ON_JS_ERROR : "+e);
				return resultArray;
			}
		},
	};
}());
