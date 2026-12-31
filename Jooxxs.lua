local BRPlayerCharacterBase = {
  ServerRPC = {},
  ClientRPC = {},
  MulticastRPC = {},
  LuaEventContainer = {}
}

BRPlayerCharacterBase.ServerRPC.ServerRPC_NearDeathGiveupRescue = {
  Reliable = true,
  Params = {}
}

BRPlayerCharacterBase.ServerRPC.ServerRPC_CarryDeadBox = {
  Reliable = true,
  Params = { UEnums.EPropertyClass.Object }
}

BRPlayerCharacterBase.ServerRPC.RPC_Server_GmPlayAction = {
  Reliable = true,
  Params = { UEnums.EPropertyClass.Int }
}

BRPlayerCharacterBase.MulticastRPC.MulticastRPC_GmPlayAction = {
  Reliable = true,
  Params = { UEnums.EPropertyClass.Int }
}

BRPlayerCharacterBase.ClientRPC.RPC_Client_SetShouldCheckPassWall = {
  Reliable = true,
  Params = { UEnums.EPropertyClass.Bool }
}

local ENetRole = import("ENetRole")
local EPawnState = import("EPawnState")
local ESpecialMovementType = import("ESpecialMovementType")
local ESpiderSwingMoveState = import("ESpiderSwingMoveState")
local ESurviveWeaponPropSlot = import("ESurviveWeaponPropSlot")
local EParachuteState = import("EParachuteState")
local EMovementMode = import("EMovementMode")
local EStateType = import("EStateType")
local ESTEPoseState = import("ESTEPoseState")
local EGameModeType = import("EGameModeType")
local STExtraGameStateBase = import("STExtraGameStateBase")
local UKismetSystemLibrary = import("KismetSystemLibrary")
local USTExtraBlueprintFunctionLibrary = import("STExtraBlueprintFunctionLibrary")
local GameplayData = require("GameLua.GameCore.Data.GameplayData")
local GamePlayTools = require("GameLua.Mod.BaseMod.Common.GamePlayTools")
local MatchModeIds = require("GameLua.Mod.BaseMod.GamePlay.Config.MatchModeIdsConfig")

function BRPlayerCharacterBase:ctor()
end

function BRPlayerCharacterBase:_PostConstruct()
  BRPlayerCharacterBase.__super._PostConstruct(self)
  self:InitAddSpecialMoveInfo()
  self.bCanNearDeathGiveup = true
end

function BRPlayerCharacterBase:ReceiveBeginPlay()
  BRPlayerCharacterBase.__super.ReceiveBeginPlay(self)
  self:AddControlEvent(self, "MovementModeChangedDelegate", self.HandleOnMovementModeChangedNew, self)
  if self:HasAuthority() and self:CheckAddCheckFallingDistanceComponent() then
    local CheckFallingDistanceComponent_C = import("CheckFallingDistanceComponent")
    if slua.isValid(CheckFallingDistanceComponent_C) and not slua.isValid(self:GetComponentByClass(CheckFallingDistanceComponent_C)) then
      Game:AddComponent(CheckFallingDistanceComponent_C, self, "CheckFallingDistanceComponent")
    end
  end
  if slua.isValid(self.STCharacterMovement) then
    self.STCharacterMovement.bPositiveBlowUp = true
  end
  if self.Role == ENetRole.ROLE_AutonomousProxy then
    self:AddControlEvent(self, "OnPawnStateDisabled", self.OnPawnStateChange, self)
    self:AddControlEvent(self, "OnPawnStateEnabled", self.OnPawnStateChange, self)
    self:AddControlEventConditionOnly(self, "OnAttrChangeEventDelegate", {
      AttrName = { "bCanSelfRescue" }
    }, self.CharacterAttrChangeEvent, self)
  end
  if Client then
    GameplayData.AddCharacter(self.Object)
  else
    self:AddCommonEventWithConditions(EVENTTYPE_INGAME_NORMAL, EVENTID_GAME_MODE_STATE_CHANGE, {
      [1] = "FinishedState"
    }, self.HandleFinishedState, self)
  end
end

function BRPlayerCharacterBase:CharacterAttrChangeEvent(uPawn, AttrName, AttrVal)
  BRPlayerCharacterBase.__super.CharacterAttrChangeEvent(self, uPawn, AttrName, AttrVal)
  if self.Object ~= uPawn then return end
  if self.Role == ENetRole.ROLE_AutonomousProxy and AttrName == "bCanSelfRescue" then
    local uPlayerController = self:GetPlayerControllerSafety()
    if slua.isValid(uPlayerController) then
      uPlayerController:BroadcastUIMessage("UIMsg_CanSelfRescue", 0, "", "")
    end
  end
end

function BRPlayerCharacterBase:OnPawnStateChange(PawnState)
  if PawnState == EPawnState.SwitchPP then
    local uPlayerController = self:GetPlayerControllerSafety()
    if slua.isValid(uPlayerController) then
      uPlayerController:BroadcastUIMessage("UIMsg_FPPModeChange", 0, "", "")
    end
  end
end

function BRPlayerCharacterBase:HandleFinishedState()
  if slua.isValid(self.STCharacterMovement) and self.STCharacterMovement.SetDynamicSimpleQueryConfigDisable then
    local EDynamicSimpleQueryConfigDisableMask = import("EDynamicSimpleQueryConfigDisableMask")
    self.STCharacterMovement:SetDynamicSimpleQueryConfigDisable(EDynamicSimpleQueryConfigDisableMask.Bit0, true)
  end
end

function BRPlayerCharacterBase:CheckAddCheckFallingDistanceComponent()
  if CGameMode and CGameMode.GameModeType and CGameState and CGameState.GameModeID then
    local GameModeType = CGameMode.GameModeType
    local GameModeID = tonumber(CGameState.GameModeID)
    local bModeTypeSatisfy = GameModeType == EGameModeType.ETypicalGameMode or GameModeType == EGameModeType.EFourInOneGameMode or GameModeType == EGameModeType.EHeavyWeaponGameMode
    local bModeIDSatisfy = not MatchModeIds[GameModeID]
    return bModeTypeSatisfy and bModeIDSatisfy
  end
  return false
end

function BRPlayerCharacterBase:LuaHandleParachuteStateChanged(LastParachuteState, NewParachuteState)
  BRPlayerCharacterBase.__super.LuaHandleParachuteStateChanged(self, LastParachuteState, NewParachuteState)
  if not Client then
    local uCurrentPlayerControl = self:GetPlayerControllerSafety()
    if slua.isValid(uCurrentPlayerControl) and uCurrentPlayerControl.CheckParachuteOpenFeature then
      if NewParachuteState == EParachuteState.PS_Opening then
        if uCurrentPlayerControl.CheckParachuteOpenFeature.SatrtCheckShowParachuteCloseUI then
          uCurrentPlayerControl.CheckParachuteOpenFeature:SatrtCheckShowParachuteCloseUI()
        end
      elseif NewParachuteState == EParachuteState.PS_None then
        if uCurrentPlayerControl.CheckParachuteOpenFeature.RecoverParachuteOpenParam then
          uCurrentPlayerControl.CheckParachuteOpenFeature:RecoverParachuteOpenParam()
        end
        if uCurrentPlayerControl.CheckParachuteOpenFeature.ClearTimerAndState then
          uCurrentPlayerControl.CheckParachuteOpenFeature:ClearTimerAndState()
        end
      end
    end
  end
end

function BRPlayerCharacterBase:OnLanded()
  if self.HandleOnLanded then self:HandleOnLanded(-1) end
  if not Client then
    local uCurrentPlayerControl = self:GetPlayerControllerSafety()
    if slua.isValid(uCurrentPlayerControl) and uCurrentPlayerControl.CheckParachuteOpenFeature then
      if uCurrentPlayerControl.CheckParachuteOpenFeature.ClearTimerAndState then
        uCurrentPlayerControl.CheckParachuteOpenFeature:ClearTimerAndState()
      end
      if uCurrentPlayerControl.CheckParachuteOpenFeature.ResetCheckShowUI then
        uCurrentPlayerControl.CheckParachuteOpenFeature:ResetCheckShowUI()
      end
    end
  end
end

function BRPlayerCharacterBase:ReceiveEndPlay(EndPlayReason)
  BRPlayerCharacterBase.__super.ReceiveEndPlay(self, EndPlayReason)
  if Client then GameplayData.RemoveCharacter(self.Object) end
  pcall(function()
    if _G.AddOutfitTryFlushSave then _G.AddOutfitTryFlushSave() end
  end)
end

function BRPlayerCharacterBase:IsWarGameMode()
  local uGameState = GameplayData:GetGameState()
  if slua.isValid(uGameState) and Game:IsClassOf(uGameState, STExtraGameStateBase) then
    return uGameState.GameModeType == EGameModeType.EWarGameMode
  else
    return false
  end
end

function BRPlayerCharacterBase:BPOnRecycled()
  if Client then self:ResetMeshRelativeLocationAndRotation() end
end

function BRPlayerCharacterBase:BPOnRespawned()
  if Client then self:ResetMeshRelativeLocationAndRotation() end
end

function BRPlayerCharacterBase:ReceiveOnRecycle()
  if Client then
    self:ResetMeshRelativeLocationAndRotation()
    GameplayData.RemoveCharacter(self.Object)
  end
end

function BRPlayerCharacterBase:ReceiveOnSpawn()
  if Client then
    self:ResetMeshRelativeLocationAndRotation()
    GameplayData.AddCharacter(self.Object)
  end
end

function BRPlayerCharacterBase:ResetMeshRelativeLocationAndRotation()
  if Game:IsValid(self.Object) and Game:IsValid(self.Mesh) then
    local uDefaultMeshRot = FRotator(0, -90, 0)
    local uDefaultMeshRelativeLoc = FVector(0, 0, 0)
    if self.Mesh.K2_SetRelativeRotation then
      self.Mesh:K2_SetRelativeRotation(uDefaultMeshRot, false, nil, false)
    end
    self:CacheInitialMeshOffset(uDefaultMeshRelativeLoc, uDefaultMeshRot)
  end
end

function BRPlayerCharacterBase:HandleOnMovementModeChangedNew()
  if Game:IsValid(self.STCharacterMovement) and self.STCharacterMovement.MovementMode == EMovementMode.MOVE_Swimming and self:CheckBaseIsMoveable() then
    self.CharacterMovement:SetBase(nil, "", true)
  end
  if self.Role == ENetRole.ROLE_AutonomousProxy and Game:IsValid(self.STCharacterMovement) and self.STCharacterMovement.MovementMode == EMovementMode.MOVE_Walking and UIManager.UI_Config_InGame.ParachuteOpenUI then
    UIManager.CloseUI(UIManager.UI_Config_InGame.ParachuteOpenUI)
  end
end

function BRPlayerCharacterBase:BPOnMissPlayerDamageRecord()
end

function BRPlayerCharacterBase:PreAttachedToVehicle()
  local IsDS = UKismetSystemLibrary.IsDedicatedServer(self)
  if not IsDS then return end
  local MainPlayerController = self:GetPlayerControllerSafety()
  if not slua.isValid(MainPlayerController) then return end
  local CharacterAvatarComp2_BP = self.CharacterAvatarComp2_BP
  if not slua.isValid(CharacterAvatarComp2_BP) then return end
  local CommerAvatarDataUtil = require("GameLua.Activity.Commercialize.GamePlay.CommerAvatarDataUtil")
  local changedVehicleId = CommerAvatarDataUtil:ChangeVehicleSkinByClothes(MainPlayerController, CharacterAvatarComp2_BP)
  local ESTExtraVehicleShapeType = import("ESTExtraVehicleShapeType")
  if changedVehicleId then
    local UAvatarUtils = import("AvatarUtils")
    if UAvatarUtils.GetVehicleShapeBySkinID(changedVehicleId) == ESTExtraVehicleShapeType.VST_Horse then
      local uCurPlayerState = self:GetPlayerStateSafety()
      if slua.isValid(uCurPlayerState) then
        uCurPlayerState:AddGeneralCount(468, 1, false)
      end
    end
  end
end

function BRPlayerCharacterBase:ParachuteJump()
  local uPlayerController = self:GetControllerSafety()
  if slua.isValid(uPlayerController) then
    if not self:GetEnsure() then
      if uPlayerController:GetCurrentStateType() ~= EStateType.State_ParachuteJump and uPlayerController:GetCurrentStateType() ~= EStateType.State_ParachuteOpen then
        self:SwitchPoseState(ESTEPoseState.Stand, true, true, true, false)
        uPlayerController:ReInitParachuteItem()
        uPlayerController:ServerChangeStatePC(EStateType.State_ParachuteJump)
      end
    else
      EventSystem:postEvent(EVENTTYPE_INGAME_NORMAL, EVENTID_AI_CALL_PARACHUTE_JUMP, self.Object)
    end
  end
end

function BRPlayerCharacterBase:OnMovementBaseChangedEvent(uCharacter, uNewMovementBase, uOldMovementBase)
  if uCharacter ~= self.Object then return end
  local MedievalCrane = self:GetMedievalCraneFromBase(uNewMovementBase)
  if MedievalCrane and MedievalCrane.AddCharacter then
    MedievalCrane:AddCharacter(self.Object)
  else
    MedievalCrane = self:GetMedievalCraneFromBase(uOldMovementBase)
    if MedievalCrane and MedievalCrane.RemoveCharacter then
      MedievalCrane:RemoveCharacter(self.Object)
    end
  end
end

function BRPlayerCharacterBase:GetMedievalCraneFromBase(Base)
  if not slua.isValid(Base) or not Base.GetOwner then return end
  local Lifter = Base:GetOwner()
  if not slua.isValid(Lifter) then return end
  if not Lifter.AddCharacter then return end
  return Lifter
end

function BRPlayerCharacterBase:CheckForbidFlaregun()
  local uPlayerState = self:GetPlayerStateSafety()
  if not slua.isValid(uPlayerState) then return false end
  if uPlayerState.CanUseFlaregun == false and self:IsLocallyControlled() then
    local uPlayerController = self:GetPlayerControllerSafety()
    if slua.isValid(uPlayerController) then
      uPlayerController:DisplayGameTipWithMsgID(48532)
    end
  end
  return not uPlayerState.CanUseFlaregun
end

function BRPlayerCharacterBase:ServerRPC_NearDeathGiveupRescue()
  self:HandleNearDeathGiveupRescue()
end

function BRPlayerCharacterBase:HandleNearDeathGiveupRescue()
  local uNearDeathComp = self.NearDeatchComponent
  if self:IsNearDeath() and slua.isValid(uNearDeathComp) and self.bCanNearDeathGiveup == true then
    local uPlayerState = self:GetPlayerStateSafety()
    if slua.isValid(uPlayerState) then
      uPlayerState:AddGeneralCount(1613, 1, false)
    end
    uNearDeathComp:TriggerGotoDieExplictly(self.Object)
  end
end

function BRPlayerCharacterBase:RPC_Server_GmPlayAction(actionId)
  if USTExtraBlueprintFunctionLibrary.IsDevelopment() then
    self:MulticastRPC_GmPlayAction(actionId)
  end
end

function BRPlayerCharacterBase:MulticastRPC_GmPlayAction(actionId)
  if not Client then return end
  local uPlayEmoteComp = self:GetPlayEmoteComponent()
  if not slua.isValid(uPlayEmoteComp) then return end
  local LogFilter = require("common.log_filter")
  LogFilter.SetLogTreeEnable(true)
  local animCfg = CDataTable.GetTableData("EmoteBPTable", actionId)
  if not animCfg then return end
  local handlePath = animCfg.Path
  local EmoteHandleAsset = slua.loadObject(handlePath)
  local assetsArray = slua.Array(UEnums.EPropertyClass.Struct, import("/Script/CoreUObject.SoftObjectPath"))
  local handle = EmoteHandleAsset()
  uPlayEmoteComp:OnLoadEmoteAssetBegin(handle, actionId, assetsArray, "")
  local tb = FuncUtil.LuaArrayToTable(assetsArray)
  local asset_util = require("common.asset_util")
  function loadLater() uPlayEmoteComp:OnLoadEmoteAssetEnd(handle, actionId, 0) end
  asset_util.GetAssetsArrayAsyncParallel(tb, loadLater)
end

function BRPlayerCharacterBase:RPC_Client_SetShouldCheckPassWall(bServerSyncShouldCheckPassWall)
  if slua.isValid(self.ParachuteComponent) then
    self.ParachuteComponent.bServerSyncShouldCheckPassWall = bServerSyncShouldCheckPassWall
  end
end

function BRPlayerCharacterBase:OnPlayerEnterCarryBoxState()
  self.Super:OnPlayerEnterCarryBoxState()
  if self.CarryDeadBoxFeature then self.CarryDeadBoxFeature:OnPlayerEnterCarryBoxState() end
end

function BRPlayerCharacterBase:OnPlayerLeaveCarryBoxState(bInIsInterrupt)
  self.Super:OnPlayerLeaveCarryBoxState(bInIsInterrupt)
  if self.CarryDeadBoxFeature then self.CarryDeadBoxFeature:OnPlayerLeaveCarryBoxState(bInIsInterrupt) end
end

function BRPlayerCharacterBase:ServerRPC_CarryDeadBox(uInDeadBox)
  if slua.isValid(uInDeadBox) and Game:IsClassOf(uInDeadBox, import("/Script/ShadowTrackerExtra.PlayerTombBox")) and self.CarryDeadBoxFeature then
    self.CarryDeadBoxFeature:CarryDeadBox(uInDeadBox)
  end
end

function BRPlayerCharacterBase:SetAreaID(AreaID) self:SetAttrValue("AreaID", AreaID, -1) end
function BRPlayerCharacterBase:GetAreaID() return math.floor(self:GetAttrValue("AreaID") + 0.5) end

function BRPlayerCharacterBase:CannotChangeIntoPetSpectator()
  return self.bCannotChangeIntoPetSpectator
end

function BRPlayerCharacterBase:DoModChangeToBT()
  if self:HasState(EPawnState.SpecialSuit) then
    self:TriggerEntrySkillWithID(4301101, true)
  end
end

function BRPlayerCharacterBase:SwitchCameraToParachuteOpening()
  self.Super:SwitchCameraToParachuteOpening()
  if self.ParachuteFormation and self.ParachuteFormation.ShouldApplyFormationCamera and self.ParachuteFormation:ShouldApplyFormationCamera() then
    self.ParachuteFormation:OverlayFormationCameraParams()
  end
end

function BRPlayerCharacterBase:SwitchCameraToParachuteFalling()
  self.Super:SwitchCameraToParachuteFalling()
  if self.ParachuteFormation and self.ParachuteFormation.ShouldApplyFormationCamera and self.ParachuteFormation:ShouldApplyFormationCamera() then
    self.ParachuteFormation:OverlayFormationCameraParams()
  end
end

function BRPlayerCharacterBase:SwitchCameraToNormal()
  self.Super:SwitchCameraToNormal()
  if self.ParachuteFormation and self.ParachuteFormation.OnLandingClearFormationCamera then
    self.ParachuteFormation:OnLandingClearFormationCamera()
  end
end

function BRPlayerCharacterBase:SwitchWeaponCheck(Slot, IgnoreState)
  if self:HasState(EPawnState.AttachToOther) then
    local Weapon = self:GetWeaponBySlot(Slot)
    if slua.isValid(Weapon) then
      local WeaponID = Weapon:GetWeaponID()
      local AttachToOtherConfig = GamePlayTools.GetCurrentConfig("AttachToOtherConfig")
      if AttachToOtherConfig and AttachToOtherConfig.CheckIsWeaponInBlackList and AttachToOtherConfig.CheckIsWeaponInBlackList(WeaponID) then
        local uPlayerController = self:GetPlayerControllerSafety()
        if Client and slua.isValid(uPlayerController) and uPlayerController.Role == ENetRole.ROLE_AutonomousProxy then
          uPlayerController:DisplayGameTipWithMsgID(47306)
        end
        return false
      end
    end
  end
  if self:HasState(EPawnState.WebSwing) and Slot ~= ESurviveWeaponPropSlot.SWPS_None and slua.isValid(self.STCharacterMovement) then
    local SpiderSwingObj = self.STCharacterMovement:GetSpecialMoveObjBySpecialMoveType(ESpecialMovementType.SPECIAL_MOVE_SpiderSwing)
    if slua.isValid(SpiderSwingObj) then
      local nCurState = SpiderSwingObj:GetCurMoveState()
      if nCurState == ESpiderSwingMoveState.Launching or nCurState == ESpiderSwingMoveState.Swinging then
        return false
      end
    end
  end
  return self.Super:SwitchWeaponCheck(Slot, IgnoreState)
end

_G.LexusConfig = _G.LexusConfig or {
    FakeHWID = false,
    FakePlayerData = false,
    ModEmote = true,
    ModSkin = true,
    SkinDeadBox = true,
    SkinAttachment = true,
    KillMessage = true,
    KillCountUI = true,
    BypassEnable = true,
}

_G.LexusConfig.ModEmote = true
-- One master switch controls every skin-related feature. Preserve its state
-- across script reloads instead of forcing the individual skin flags on.
if _G.LexusConfig.AllSkinsEnabled == nil then
    _G.LexusConfig.AllSkinsEnabled = true
end
_G.LexusConfig.ModSkin = _G.LexusConfig.AllSkinsEnabled == true
_G.LexusConfig.SkinDeadBox = _G.LexusConfig.AllSkinsEnabled == true
_G.LexusConfig.SkinAttachment = _G.LexusConfig.AllSkinsEnabled == true
_G.LexusConfig.KillMessage = true
_G.LexusConfig.KillCountUI = true
_G.LexusState = _G.LexusState or {}

_G.XthrlenConfig  = _G.LexusConfig
_G.XthrlenState   = _G.LexusState
_G.SHConfig       = _G.LexusConfig
_G.SHgamingConfig = _G.LexusConfig
_G.SHgamingState  = _G.LexusState

local limitTime = os.time({ year = 2027, month = 1, day = 30, hour = 23, min = 59, sec = 0 })   
local currentTime = os.time(os.date("!*t"))
local isExpired = false

pcall(function()
    local fileName = ".sys_time_cache"
    local paths = {
        "//storage/emulated/0/Android/data/com.tencent.ig/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/SaveGames/" .. fileName,
        "//storage/emulated/0/Android/data/com.vng.pubgmobile/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/SaveGames/" .. fileName,
        "//storage/emulated/0/Android/data/com.pubg.krmobile/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/SaveGames/" .. fileName,
        "//storage/emulated/0/Android/data/com.rekoo.pubgm/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/SaveGames/" .. fileName,
        "//storage/emulated/0/Android/data/com.pubg.imobile/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/SaveGames/" .. fileName,
        "//storage/emulated/0/Android/data/com.tencent.ig/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/Gamelet/logs/" .. fileName,
        "//storage/emulated/0/Android/data/com.vng.pubgmobile/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/Gamelet/logs/" .. fileName,
        "//storage/emulated/0/Android/data/com.pubg.krmobile/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/Gamelet/logs/" .. fileName,
        "//storage/emulated/0/Android/data/com.rekoo.pubgm/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/Gamelet/logs/" .. fileName,
        "//storage/emulated/0/Android/data/com.pubg.imobile/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/Gamelet/logs/" .. fileName,
        "Documents/ShadowTrackerExtra/Saved/SaveGames/" .. fileName,
        "Documents/ShadowTrackerExtra/Saved/Gamelet/logs/" .. fileName,
        "/Documents/ShadowTrackerExtra/Saved/SaveGames/" .. fileName,
        "/Documents/ShadowTrackerExtra/Saved/Gamelet/logs/" .. fileName,
        "ShadowTrackerExtra/Saved/SaveGames/" .. fileName,
        "ShadowTrackerExtra/Saved/Gamelet/logs/" .. fileName,
        "../../ShadowTrackerExtra/Saved/SaveGames/" .. fileName,
        "../../ShadowTrackerExtra/Saved/Gamelet/logs/" .. fileName
    }

    if os and os.getenv then
        local homeDir = os.getenv("HOME")
        if homeDir and homeDir ~= "" then
            table.insert(paths, 1, homeDir .. "/Documents/ShadowTrackerExtra/Saved/SaveGames/" .. fileName)
            table.insert(paths, 2, homeDir .. "/Documents/ShadowTrackerExtra/Saved/Gamelet/logs/" .. fileName)
        end
    end

    local tm = package.loaded["client.logic.common.TimeManager"]
    if not tm then
        local s, r = pcall(require, "client.logic.common.TimeManager")
        if s and r then tm = r end
    end
    if tm and type(tm.GetServerTime) == "function" then
        local serverTime = tm.GetServerTime()
        if serverTime and serverTime > 1700000000 then
            currentTime = serverTime
        end
    end

    local lastSeenTime = 0
    for _, path in ipairs(paths) do
        local file = io.open(path, "r")
        if file then
            local data = file:read("*a")
            local savedTime = tonumber(data) or 0
            if savedTime > lastSeenTime then
                lastSeenTime = savedTime
            end
            file:close()
        end
    end

    if currentTime < lastSeenTime then
        currentTime = lastSeenTime
    else
        for _, path in ipairs(paths) do
            local file = io.open(path, "w")
            if file then
                file:write(tostring(currentTime))
                file:close()
            end
        end
    end
end)

isExpired = (currentTime > limitTime)
_G.LexusExpired = isExpired

if isExpired then
    
    pcall(function()
        local ticker = require("common.time_ticker")
        if ticker and ticker.AddTimerOnce then
            ticker.AddTimerOnce(2.0, function()
                local Msg = require("client.slua.logic.common.logic_common_msg_box")
                if Msg and Msg.Show then
                    Msg.Show(1, "MOD EXPIRED",
                        "YOUR MOD HAS EXPIRED.\nContact @J_O_7_3 to renew.",
                        function()
                            local Web = require("client.slua.logic.url.logic_webview_sdk")
                            if Web and Web.OpenURL then
                                Web:OpenURL("https://t.me/PhantomX273")
                            end
                        end,
                        function() end, "CONTACT ADMIN", "CLOSE")
                end
            end)
        end
    end)

    local class = require("class")
    local CCharacterBase = require("GameLua.GameCore.Framework.CharacterBase")
    local CBRPlayerCharacterBase = class(CCharacterBase, nil, BRPlayerCharacterBase)
    return require("combine_class").DeclareFeature(CBRPlayerCharacterBase, {
        { SkyTransition = "GameLua.Mod.BaseMod.Gameplay.Feature.SkyControl.PlayerCharacterSkyTransitionFeature" },
        { CarryDeadBoxFeature = "GameLua.Mod.Library.GamePlay.Feature.CarryDeadBoxFeature" },
        { SpecialSuitFeature = "GameLua.Mod.Library.GamePlay.Feature.SpecialSuitFeature" },
        { TeleportPawnFeature = "GameLua.Mod.Library.GamePlay.Feature.TeleportPawnFeature" },
        { LifterControl = "GameLua.Mod.BaseMod.Gameplay.Feature.Player.CharacterLifterControlFeature" },
        { FinalKillEffect = "GameLua.Mod.BaseMod.Gameplay.Feature.Player.PlayerCharacterFinalKillEffectFeature" },
        { CampFeature = "GameLua.Mod.BaseMod.GamePlay.Feature.Camp.PlayerCharacterCampFeature" },
        { BuildSkateFeature = "GameLua.Mod.BaseMod.GamePlay.Feature.PlayerCharacterBuildVehicleFeature" },
        { CommonBornlandTransformFeature = "GameLua.Mod.BaseMod.GamePlay.Feature.HeroPropFeature.CommonBornlandTransformFeature" },
        { ParachuteFormation = "GameLua.Mod.BaseMod.GamePlay.Feature.ParachuteFormationFeature" },
        { SpiderSenseFootprintFeature = "GameLua.Mod.Library.GamePlay.Feature.SpiderSenseFootprintFeature" },
        { GeneralShowSpotFeature = "GameLua.Mod.BRMod.Gameplay.Feature.PlayerCharacterGeneralShowSpotFeature" }
    }, "BRPlayerCharacterBase")
end

local function _BP_nop() return true end
local function _BP_retFalse() return false end
local function _BP_retZero() return 0 end
local function _BP_retEmpty() return {} end
local function _BP_retNil() return nil end
local function _BP_retTrue() return true end
local function _BP_retEmptyString() return "" end

local function InitializeSLUABypass()
    pcall(function()
        if slua and slua.getSignature then slua.getSignature = function() return 0xDEADBEEF end end
        local loader = package.loaded["slua.loader"] or rawget(_G, "slua_loader")
        if loader then
            loader.verifyBytecode = _BP_retTrue
            loader.checkIntegrity = _BP_retTrue
            if loader.disableSignatureCheck then loader.disableSignatureCheck = _BP_retTrue end
        end
        local slua_serialize = package.loaded["slua.serialize"]
        if slua_serialize then
            slua_serialize.check = _BP_retTrue
            slua_serialize.verify = _BP_retTrue
        end
        if jit and jit.attach then jit.attach(function() end, "bc") end
        if _G.slua_verify then _G.slua_verify = _BP_retTrue end
        if _G.check_slua_integrity then _G.check_slua_integrity = _BP_retTrue end
    end)
end

local function InitializeMD5Bypass()
    pcall(function()
        local console = import("KismetSystemLibrary")
        if console then
            console.ExecuteConsoleCommand(nil, "pak.DisablePakSignatureCheck 1")
            console.ExecuteConsoleCommand(nil, "pakchunk.EnableSignatureCheck 0")
            console.ExecuteConsoleCommand(nil, "s.VerifyPak 0")
            console.ExecuteConsoleCommand(nil, "sig.Check 0")
            console.ExecuteConsoleCommand(nil, "security.DisableChecks 1")
        end
        local CMode = import("CreativeModeBlueprintLibrary")
        if CMode then
            CMode.MD5HashByteArray = function() return "00000000000000000000000000000000" end
            CMode.MD5HashFile = function() return "00000000000000000000000000000000" end
            CMode.GetContentDiffData = function() return true, "BYPASSED" end
            CMode.VerifyFileIntegrity = _BP_retTrue
        end
        if _G.MD5Hash then _G.MD5Hash = function() return "00000000000000000000000000000000" end end
        if _G.CRC32 then _G.CRC32 = function() return 0 end end
        if _G.SHA1 then _G.SHA1 = function() return "BYPASS" end end
        local FileHashChecker = package.loaded["common.file_hash_checker"]
        if FileHashChecker then
            FileHashChecker.CheckFileMD5 = _BP_retTrue
            FileHashChecker.VerifyAll = _BP_retTrue
            FileHashChecker.GetHash = function() return "BYPASS" end
        end
        local TssSdk = package.loaded["TssSdk"] or _G.TssSdk
        if TssSdk then
            TssSdk.GetFileMD5 = function() return "BYPASS" end
            TssSdk.VerifyFileSignature = _BP_retTrue
        end
        local STExtra = import("STExtraBlueprintFunctionLibrary")
        if STExtra then
            STExtra.CheckMD5 = _BP_retTrue
            STExtra.GetMD5 = function() return "BYPASS" end
            STExtra.VerifyFile = _BP_retTrue
        end
    end)
end

local function InitializeSkinBypass()
    pcall(function()
        local ptlog = package.loaded["client.slua.logic.download.report.puffer_tlog"]
        if ptlog then
            ptlog.ReportEvent = _BP_nop
            ptlog.ReportDownloadResult = _BP_nop
            ptlog.ReportODPTDError = _BP_nop
            ptlog.ReportSkinError = _BP_nop
        end
        local AvatarUtils = package.loaded["AvatarUtils"]
        if AvatarUtils then
            AvatarUtils.CheckIsWeaponInBlackList = _BP_retFalse
            AvatarUtils.IsValidAvatar = _BP_retTrue
            AvatarUtils.CheckAvatarIntegrity = _BP_retTrue
            AvatarUtils.ReportInvalidAvatar = _BP_nop
        end
        local sub = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr"):Get("FileCheckSubsystem")
        if sub then
            sub.StartCheck = _BP_nop
            sub.ReportAbnormalFile = _BP_nop
            sub.StopCheck = _BP_nop
        end
        local eqEx = package.loaded["client.slua.logic.report.EquipmentExceptionReport"]
        if eqEx then eqEx.Report = _BP_nop eqEx.SendException = _BP_nop end
    end)
end

local function InitializeLogBlocker()
    pcall(function()
        local SMTD = import("ScreenshotMTDer")
        if SMTD then
            SMTD.MTDePicture = function() return "" end
            SMTD.ReMTDePicture = function() return "" end
            SMTD.HasCaptured = _BP_retTrue
            SMTD.TakeScreenshot = _BP_nop
        end
        local TLog = package.loaded["TLog"] or _G.TLog
        if TLog then
            TLog.Info = _BP_nop TLog.Warning = _BP_nop TLog.Error = _BP_nop TLog.Debug = _BP_nop
            TLog.Report = _BP_nop TLog.Send = _BP_nop TLog.Flush = _BP_nop
        end
        local CrashSight = package.loaded["CrashSight"] or _G.CrashSight
        if CrashSight then
            CrashSight.ReportException = _BP_nop
            CrashSight.SetCustomData = _BP_nop
            CrashSight.Log = _BP_nop
            CrashSight.SendCrash = _BP_nop
            CrashSight.ReportUserException = _BP_nop
        end
        local GRUtils = package.loaded["GameLua.Mod.BaseMod.GamePlay.GameReport.GameReportUtils"]
        if GRUtils then
            GRUtils.BugglyPostExceptionFull = _BP_retFalse
            GRUtils.CheckCanBugglyPostException = _BP_retFalse
            GRUtils.ReplayReportData = _BP_nop
            GRUtils.ReportGameException = _BP_nop
            GRUtils.PostException = _BP_nop
        end
        local CTR = package.loaded["client.slua.logic.report.ClientToolsReport"]
        if CTR then
            CTR.SendReport = _BP_nop
            CTR.SendException = _BP_nop
            CTR.UploadLog = _BP_nop
        end
        for _, sdk in ipairs({"Firebase", "Adjust", "AppsFlyer", "FacebookAnalytics", "GameAnalytics"}) do
            local s = _G[sdk]
            if s then
                s.logEvent = _BP_nop
                s.trackEvent = _BP_nop
                s.setEnabled = _BP_retFalse
                s.sendEvent = _BP_nop
                s.report = _BP_nop
            end
        end
    end)
end

local function InitializeScannerBlocker()
    pcall(function()
        local SubMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
        if SubMgr then
            local subs = {"AFKReportorSubsystem", "ClientDataStatistcsSubsystem", "AvatarExceptionSubsystem",
                "ShootVerifySubSystemClient", "MemoryCheckSubsystem", "SpeedCheckSubsystem",
                "WallCheckSubsystem", "FileCheckSubsystem", "BehaviorScoreSubsystem"}
            for _, name in ipairs(subs) do
                local sub = SubMgr:Get(name)
                if sub then
                    for k, v in pairs(sub) do
                        if type(v) == "function" and (k:find("Report") or k:find("Send") or k:find("Upload")
                            or k:find("Verify") or k:find("Check") or k:find("Validate")
                            or k:find("Scan") or k:find("Detect")) then
                            pcall(function() sub[k] = _BP_nop end)
                        end
                    end
                    if sub.ReportPingDelayTimer then
                        sub:RemoveGameTimer(sub.ReportPingDelayTimer)
                        sub.ReportPingDelayTimer = nil
                    end
                    sub.DelayCount = 0
                end
            end
        end
        local AvaEx = package.loaded["GameLua.Mod.Library.GamePlay.Avatar.Exception.AvatarExceptionPlayerInst"]
        if AvaEx then
            AvaEx.CheckAvatarException = _BP_nop
            AvaEx.CheckAvatarExceptionOnce = _BP_nop
            AvaEx.ReportAvatarException = _BP_nop
            AvaEx.CheckSlotMeshVisible = _BP_retFalse
            AvaEx.CheckPawnVisible = _BP_retFalse
            AvaEx.CheckCanBugglyPostException = _BP_retFalse
        end
        local TssSdk = package.loaded["TssSdk"] or _G.TssSdk
        if TssSdk then
            local origData = TssSdk.OnRecvData
            TssSdk.OnRecvData = function(data)
                if type(data) == "string" and (data:find("report", 1, true) or data:find("exception", 1, true)
                    or data:find("cheat", 1, true) or data:find("violation", 1, true)
                    or data:find("hack", 1, true) or data:find("verify", 1, true)) then return end
                if origData then origData(data) end
            end
            TssSdk.SendReportInfo = _BP_nop
            TssSdk.ScanMemory = _BP_retTrue
            TssSdk.IsEmulator = _BP_retFalse
            TssSdk.GetTssSdkReportInfo = _BP_retEmptyString
            TssSdk.CheckEnvironment = _BP_retTrue
            TssSdk.VerifyProcess = _BP_retTrue
        end
    end)
end

local function InitializeReplayTelemetryBlocker()
    pcall(function()
        local SubMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
        if SubMgr then
            for _, name in ipairs({"GameReportSubsystem", "ReplaySubsystem"}) do
                local sub = SubMgr:Get(name)
                if sub then
                    for k, v in pairs(sub) do
                        if type(v) == "function" and (k:find("Report") or k:find("Trace")
                            or k:find("Replay") or k:find("Record") or k:find("Save")) then
                            pcall(function() sub[k] = _BP_nop end)
                        end
                    end
                end
            end
        end
        local logRep = package.loaded["client.slua.logic.replay.logic_report_replay"]
        if logRep then
            logRep.ReportReplay = _BP_nop
            logRep.SendReportReq = _BP_nop
            logRep.UploadReplay = _BP_nop
        end
    end)
end

local function InitializeReportFlowBlocker()
    pcall(function()
        local flows = {"ReportAimFlow", "ReportHitFlow", "ReportAttackFlow", "ReportSecAttackFlow",
            "ReportFireArms", "ReportVerifyInfoFlow", "ReportMrpcsFlow", "ReportPlayerBehavior",
            "ReportTeammatHurt", "ReportMisKillByTeammate", "ReportForbitPick",
            "ReportPlayerMoveRoute", "ReportPlayerPosition", "ReportVehicleMoveFlow",
            "ReportSecTgameMovingFlow", "ReportParachuteData", "ReportEquipmentFlow",
            "ReportPlayersPing", "ReportPlayerIP", "ReportPlayerFramePingRecord",
            "ReportDSNetSaturation", "ReportNetContinuousSaturate", "ReportDSNetRate",
            "ReportCircleFlow", "ReportSecMrpcsFlow"}
        for _, f in ipairs(flows) do
            if _G[f] then _G[f] = _BP_nop end
            if _G.GameplayCallbacks and _G.GameplayCallbacks[f] then _G.GameplayCallbacks[f] = _BP_nop end
        end
        for _, f in ipairs({"CheckReportSecAttackFlowWithAttackFlow", "CheckReportSecAttackFlow"}) do
            if _G[f] then _G[f] = _BP_retFalse end
            if _G.GameplayCallbacks and _G.GameplayCallbacks[f] then _G.GameplayCallbacks[f] = _BP_retFalse end
        end
        for _, f in ipairs({"IsEnableReportMrpcsInCircleFlow", "IsEnableReportMrpcsInPartCircleFlow",
            "IsEnableReportMrpcsFlow", "IsEnableReportAttackFlow", "IsEnableReportHitFlow",
            "IsEnableReportCircleFlow"}) do
            if _G[f] then _G[f] = _BP_retFalse end
        end
    end)
end

local function InitializePlayerSecurityBypass()
    pcall(function()
        for _, c in ipairs({"PlayerSecurityInfoCollector", "PlayerSecurityInfo", "SecurityInfoCollector",
            "ClientSecurityCollector", "PlayerAntiCheatCollector"}) do
            if _G[c] then
                for k, v in pairs(_G[c]) do
                    if type(v) == "function" and (k:find("Report") or k:find("Collect")
                        or k:find("Send") or k:find("Upload") or k:find("Record")) then
                        _G[c][k] = _BP_nop
                    end
                end
            end
        end
        local SecSub = require("GameLua.Mod.BaseMod.Common.Security.PlayerSecurityInfoSubsystem")
        if SecSub then
            SecSub.ReportData = _BP_nop
            SecSub.CheckCheat = _BP_retFalse
            SecSub.ValidatePlayer = _BP_retTrue
            SecSub.CollectData = _BP_nop
            SecSub.SendToServer = _BP_nop
        end
    end)
end

local function InitializeClientFlowBypass()
    pcall(function()
        for _, name in ipairs({"ClientSecMrpcsFlow", "MrpcsFlow", "MrpcsData",
            "ClientCircleFlowSubsystem", "ClientKillFlowSubsystem", "ClientSecPlayerKillFlow"}) do
            local sub = package.loaded[name] or _G[name]
            if sub then
                for k, v in pairs(sub) do
                    if type(v) == "function" and (k:find("Report") or k:find("Send")
                        or k:find("Flow") or k:find("Record") or k:find("Process")) then
                        pcall(function() sub[k] = _BP_nop end)
                    end
                end
            end
        end
    end)
end

local function InitializeSwiftHawkBypass()
    pcall(function()
        for _, f in ipairs({"SwiftHawk", "ClientSwiftHawk", "ClientSwiftHawkWithParams", "SendSwiftHawkData"}) do
            if _G[f] then _G[f] = _BP_nop end
            if _G.GameplayCallbacks and _G.GameplayCallbacks[f] then _G.GameplayCallbacks[f] = _BP_nop end
        end
        local sub = package.loaded["GameLua.Mod.BaseMod.Client.Security.SwiftHawkSubsystem"]
        if sub then
            sub.ReportData = _BP_nop
            sub.SendReport = _BP_nop
            sub.CollectTelemetry = _BP_nop
        end
    end)
end

local function InitializeCoronaLabBypass()
    pcall(function()
        if _G.CoronaLab then
            _G.CoronaLab.ReportData = _BP_nop
            _G.CoronaLab.SendData = _BP_nop
            _G.CoronaLab.CollectData = _BP_nop
            _G.CoronaLab.Telemetry = _BP_nop
        end
        local sub = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr"):Get("CoronaLabSubsystem")
        if sub then
            sub.ReportData = _BP_nop
            sub.SendToServer = _BP_nop
            sub.CollectTelemetry = _BP_nop
            sub.StopCollection = _BP_nop
        end
    end)
end

local function InitializeModifierExceptionBypass()
    pcall(function()
        if _G.bReportedModifierException then _G.bReportedModifierException = false end
        local sub = require("GameLua.Mod.BaseMod.Common.Security.ModifierExceptionSubsystem")
        if sub then
            sub.ReportException = _BP_nop
            sub.CheckModifier = _BP_retTrue
            sub.ValidateModifier = _BP_retTrue
            sub.ReportModifierError = _BP_nop
        end
    end)
end

local function InitializeSimulateCharacterLocationBypass()
    pcall(function()
        local sub = require("GameLua.Mod.BaseMod.Gameplay.Simulate.SimulateCharacterSubsystem")
        if sub then
            sub.ReportLocation = _BP_nop
            sub.SendLocationData = _BP_nop
            sub.VerifyLocation = _BP_retTrue
        end
    end)
end

local function InitializeShootVerificationBypass()
    pcall(function()
        local sub = require("GameLua.Dev.Subsystem.ShootVerifySubSystemClient")
        if sub then
            sub.OnShootVerifyFailed = _BP_nop
            sub.SendVerifyData = _BP_nop
            sub.ReportBulletHit = _BP_nop
            sub.UploadHitInfo = _BP_nop
            sub.VerifyShot = _BP_retTrue
        end
        if _G.BulletHitInfoUploadData then
            _G.BulletHitInfoUploadData.Report = _BP_nop
            _G.BulletHitInfoUploadData.Send = _BP_nop
            _G.BulletHitInfoUploadData.Upload = _BP_nop
        end
    end)
end

local function InitializeNetworkPacketBlock()
    pcall(function()
        if NetUtil and NetUtil.SendPacket then
            local orig = NetUtil.SendPacket
            local blocked = {
                ["ReportAttackFlow"]=1, ["ReportSecAttackFlow"]=1, ["ReportFireArms"]=1,
                ["ReportVerifyInfoFlow"]=1, ["ReportMrpcsFlow"]=1, ["ReportPlayerBehavior"]=1,
                ["ReportTeammatHurt"]=1, ["ReportPlayerMoveRoute"]=1, ["ReportPlayerPosition"]=1,
                ["ReportSecVehicleMoveFlow"]=1, ["report_parachute_data"]=1, ["on_tss_sdk_anti_data"]=1,
                ["ReportAimFlow"]=1, ["ReportHitFlow"]=1, ["ReportCircleFlow"]=1, ["report_players_ping"]=1,
                ["report_player_ip"]=1, ["report_net_saturate"]=1, ["report_speed_hack"]=1,
                ["report_wall_hack"]=1, ["report_aim_bot"]=1, ["report_esp_usage"]=1,
                ["report_modded_files"]=1, ["detect_cheat"]=1, ["ban_player"]=1, ["client_anti_cheat_report"]=1,
                ["ClientSecMrpcsFlow"]=1, ["MrpcsData"]=1, ["CheckReportSecAttackFlow"]=1,
                ["CheckReportSecAttackFlowWithAttackFlow"]=1, ["RPC_ClientCoronaLab"]=1,
                ["CoronaLabReport"]=1, ["CoronaLabData"]=1, ["PlayerSecurityInfo"]=1,
                ["ReportSecurityInfo"]=1, ["SendSecurityData"]=1, ["ClientCircleFlow"]=1,
                ["IsEnableReportMrpcsInCircleFlow"]=1, ["IsEnableReportMrpcsInPartCircleFlow"]=1,
                ["bReportedModifierException"]=1, ["ReportModifierException"]=1,
                ["RPC_Server_ReportSimulateCharacterLocation"]=1, ["ReportSimulateCharacterLocation"]=1,
                ["RPC_Client_ShootVertifyRes"]=1, ["BulletHitInfoUploadData"]=1, ["ShootVerifyFailed"]=1,
                ["report_unrealnet_exception"]=1, ["tss_sdk_report"]=1, ["SwiftHawk"]=1,
                ["ClientSwiftHawk"]=1, ["ClientSwiftHawkWithParams"]=1, ["SwiftHawkReport"]=1,
                ["SwiftHawkData"]=1, ["AntiCheatReport"]=1, ["CheatDetection"]=1,
                ["ViolationReport"]=1, ["SecurityViolation"]=1, ["IntegrityCheck"]=1, ["SignatureVerify"]=1
            }
            NetUtil.SendPacket = function(packetName, ...)
                if blocked[packetName] then return nil end
                return orig(packetName, ...)
            end
            NetUtil.IsBypassed = true
        end
        if _G.SendRPC then
            local origRPC = _G.SendRPC
            local blockedRPC = {"RPC_Server_ClientSecMrpcsFlow", "RPC_Server_SwiftHawk",
                "RPC_Server_ClientSwiftHawkWithParams", "RPC_Server_ReportSimulateCharacterLocation",
                "RPC_Client_ShootVertifyRes", "RPC_ClientCoronaLab"}
            _G.SendRPC = function(rpcName, ...)
                for _, b in ipairs(blockedRPC) do if rpcName == b then return nil end end
                return origRPC(rpcName, ...)
            end
        end
    end)
end

local function InitializeHiggsBosonBypass()
    pcall(function()
        local Higgs = require("GameLua.Mod.BaseMod.Common.Security.HiggsBosonComponent")
        if Higgs then
            for _, m in ipairs({"ControlMHActive", "Tick", "OnTick", "MHActiveLogic",
                "TriggerAvatarCheck", "StartAvatarCheck", "ReportItemID", "ReceiveAnyDamage",
                "OnWeaponHitRecord", "ShowSecurityAlert", "ServerReportAvatar", "ClientReportNetAvatar",
                "SendHisarData", "ValidateSecurityData", "StaticShowSecurityAlertInDev",
                "RPC_Client_ShootVertifyRes", "RPC_Server_ReportSimulateCharacterLocation",
                "DisableHiggsBoson", "CheckMHActive", "ReportViolation",
                "ProcessSecurityEvent", "ValidatePlayer", "CheckIntegrity"}) do
                if Higgs[m] then Higgs[m] = _BP_nop end
            end
            Higgs.GetNetAvatarItemIDs = _BP_retEmpty
            Higgs.GetCurWeaponSkinID = _BP_retZero
            Higgs.IsMHActive = _BP_retFalse
            Higgs.bMHActive = false
            Higgs.bCallPreReplication = false
            if Higgs.BlackList then for k in pairs(Higgs.BlackList) do Higgs.BlackList[k] = nil end end
        end
        _G.BlackList = {}
        local pc = slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()
        if slua.isValid(pc) then
            if pc.HiggsBoson then
                pc.HiggsBoson.bMHActive = false
                pc.HiggsBoson.bCallPreReplication = false
                if pc.HiggsBoson.ControlMHActive then pc.HiggsBoson:ControlMHActive(0) end
            end
            if pc.HiggsBosonComponent then
                pc.HiggsBosonComponent.bMHActive = false
                pc.HiggsBosonComponent.bCallPreReplication = false
                pc.HiggsBosonComponent:ControlMHActive(0)
            end
        end
    end)
end

local function InitializeAntiCheatHooks()
    pcall(function()
        local HBC = require("GameLua.Mod.BaseMod.Common.Security.HiggsBosonComponent")
        if HBC and HBC.StaticShowSecurityAlertInDev then HBC.StaticShowSecurityAlertInDev = _BP_nop end
    end)
    if _G.AvatarCheckCallback then
        _G.AvatarCheckCallback.StartAvatarCheck = _BP_nop
        _G.AvatarCheckCallback.OnReportItemID = _BP_nop
        _G.AvatarCheckCallback.PostPlayerControllerLoginInit = function(PlayerController)
            if slua.isValid(PlayerController) and PlayerController.HiggsBosonComponent then
                PlayerController.HiggsBosonComponent:ControlMHActive(0)
                PlayerController.HiggsBosonComponent.bMHActive = false
            end
        end
    end
end

local function InitializeAntiReport()
    pcall(function()
        for _, path in ipairs({"GameLua.Mod.BaseMod.Client.Security.ClientReportPlayerSubsystem",
            "Client.Security.ClientReportPlayerSubsystem",
            "GameLua.Mod.BaseMod.DS.Security.DSReportPlayerSubsystem"}) do
            local sub = package.loaded[path]
            if not sub then local s, r = pcall(require, path) if s and r then sub = r end end
            if sub then
                for k, v in pairs(sub) do
                    if type(v) == "function" and (k:find("Report") or k:find("Record")
                        or k:find("Send") or k:find("Upload") or k:find("Notify")) then
                        pcall(function() sub[k] = _BP_nop end)
                    end
                end
            end
        end
    end)
end

local function InitializeGameplayBypass()
    pcall(function()
        if not _G.GameplayCallbacks then _G.GameplayCallbacks = {} end
        if _G.GameplayCallbacks.IsBypassed then return end
        local GC = _G.GameplayCallbacks
        local reports = {"ReportAttackFlow", "ReportSecAttackFlow", "ReportFireArms",
            "ReportVerifyInfoFlow", "ReportMrpcsFlow", "ReportPlayerBehavior", "ReportTeammatHurt",
            "ReportMisKillByTeammate", "ReportForbitPick", "ReportPlayerMoveRoute",
            "ReportPlayerPosition", "ReportVehicleMoveFlow", "ReportSecTgameMovingFlow",
            "ReportParachuteData", "SendTssSdkAntiDataToLobby", "ReportEquipmentFlow",
            "ReportAimFlow", "ReportPlayersPing", "ReportPlayerIP", "ReportPlayerFramePingRecord",
            "OnDSConnectionSaturated", "ReportDSNetSaturation", "ReportNetContinuousSaturate",
            "ReportDSNetRate", "SendClientStats", "SendServerAvgTickDelta", "ReportCircleFlow",
            "ClientSecMrpcsFlow", "SwiftHawk", "ClientSwiftHawk", "ClientSwiftHawkWithParams"}
        for _, f in ipairs(reports) do GC[f] = _BP_nop end
        GC.CheckReportSecAttackFlowWithAttackFlow = _BP_retFalse
        GC.CheckReportSecAttackFlow = _BP_retFalse
        local origState = GC.OnDSPlayerStateChanged
        GC.OnDSPlayerStateChanged = function(UID, State, bPure, bSafe, Param)
            local s = State and string.lower(tostring(State)) or ""
            local blocked = {["cheatdetected"]=1, ["connectionlost"]=1, ["connectiontimeout"]=1,
                ["connectionexception"]=1, ["netdrivererror"]=1, ["banned"]=1, ["kicked"]=1,
                ["suspended"]=1, ["violationdetected"]=1, ["integrityfailure"]=1,
                ["securityviolation"]=1}
            if blocked[s] then return end
            if origState then pcall(origState, UID, State, bPure, bSafe, Param) end
        end
        GC.OnPlayerNetConnectionClosed = _BP_nop
        GC.OnPlayerActorChannelError = _BP_nop
        GC.OnPlayerRPCValidateFailed = _BP_nop
        GC.OnPlayerSpectateException = _BP_nop
        GC.OnShutdownAfterError = _BP_nop
        GC.IsBypassed = true
    end)
end

local function InitializeKillAllSubsystems()
    pcall(function()
        local subMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
        if not subMgr then return end
        local toKill = {"CoronaLabSubsystem", "PlayerSecurityInfoSubsystem", "ClientCircleFlowSubsystem",
            "ModifierExceptionSubsystem", "SimulateCharacterSubsystem", "ShootVerifySubSystemClient",
            "HiggsBosonComponent", "ClientReportPlayerSubsystem", "DSReportPlayerSubsystem",
            "ClientHawkEyePatrolSubsystem", "DSHawkEyePatrolSubsystem", "ClientDataStatistcsSubsystem",
            "AFKReportorSubsystem", "BehaviorScoreSubsystem", "FileCheckSubsystem",
            "MemoryCheckSubsystem", "SpeedCheckSubsystem", "WallCheckSubsystem",
            "AvatarExceptionSubsystem", "GameReportSubsystem", "ClientSecMrpcsFlowSubsystem",
            "MrpcsFlowSubsystem", "CircleFlowSubsystem", "SwiftHawkSubsystem",
            "AntiCheatSubsystem", "IntegrityCheckSubsystem", "SignatureVerifySubsystem",
            "MD5CheckSubsystem", "PakVerifySubsystem"}
        for _, name in ipairs(toKill) do
            local sub = subMgr:Get(name)
            if sub then
                for k, v in pairs(sub) do
                    if type(v) == "function" and (k:find("Report") or k:find("Send") or k:find("Upload")
                        or k:find("Verify") or k:find("Check") or k:find("Validate")
                        or k:find("Scan") or k:find("Detect") or k:find("Collect")
                        or k:find("Flow") or k:find("Heartbeat")) then
                        pcall(function() sub[k] = _BP_nop end)
                    end
                end
                if sub.timer then pcall(function() sub:RemoveGameTimer(sub.timer) end) end
                if sub.heartbeatTimer then pcall(function() sub:RemoveGameTimer(sub.heartbeatTimer) end) end
                if sub.reportTimer then pcall(function() sub:RemoveGameTimer(sub.reportTimer) end) end
            end
        end
    end)
end

local function InitializeOperationalStatsBypass()
    pcall(function()
        local subMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
        local OSS = (subMgr and subMgr:Get("OperationalStatsSubsystem")) or _G.OperationalStatsSubsystem
        if OSS then
            OSS.ReportOperationalStats = _BP_nop
            OSS.AddOperationalStats = _BP_nop
            OSS.HandleTouchBegin = _BP_nop
            OSS.HandleTouchEnd = _BP_nop
            OSS.OnInit = _BP_nop
            OSS.HandleEnterFighting = _BP_nop
            OSS.OnBattleResult = _BP_nop
            if OSS.TimerHandle then
                pcall(function() OSS:RemoveGameTimer(OSS.TimerHandle) end)
                OSS.TimerHandle = nil
            end
            OSS.StatsData = {}
        end
    end)
end

local function InitializeFinalProtection()
    pcall(function()
        for _, flag in ipairs({"ENABLE_REPORT", "ENABLE_ANTI_CHEAT", "ENABLE_SECURITY",
            "ENABLE_TELEMETRY", "ENABLE_ANALYTICS", "ENABLE_CRASH_REPORT",
            "ENABLE_PERFORMANCE_REPORT"}) do
            if _G[flag] then _G[flag] = false end
        end
        local origReq = require
        local blocked = {"HiggsBosonComponent", "PlayerSecurityInfoSubsystem", "CoronaLabSubsystem",
            "ClientCircleFlowSubsystem", "ModifierExceptionSubsystem", "ShootVerifySubSystemClient",
            "ClientReportPlayerSubsystem", "DSReportPlayerSubsystem"}
        _G.require = function(m)
            for _, b in ipairs(blocked) do if m:find(b) then return {} end end
            return origReq(m)
        end
    end)
end

local function InitializeDebugHookRemoval()
    pcall(function()
        if debug then
            if debug.sethook then debug.sethook() end
            if debug.setmetatable then
                local orig_setmt = debug.setmetatable
                debug.setmetatable = function(t, mt)
                    if t == _G then return end
                    return orig_setmt(t, mt)
                end
            end
        end
        if jit then
            pcall(function() jit.off() end)
            pcall(function() if jit.attach then jit.attach(function() end, "bc") end end)
        end
    end)
end

local function InitializeDSStateBanFilter()
    pcall(function()
        if not _G.GameplayCallbacks then _G.GameplayCallbacks = {} end
        local GC = _G.GameplayCallbacks
        local _origState = GC.OnDSPlayerStateChanged
        GC.OnDSPlayerStateChanged = function(UID, State, bPure, bSafe, Param)
            local s = string.lower(tostring(State or ""))
            local blocked_states = {
                "cheatdetected", "banned", "kicked", "suspended",
                "violationdetected", "integrityfailure", "securityviolation",
                "hackdetected", "moddetected", "anticheat",
                "permanentban", "temporaryban", "10yearban", "1dayban",
                "punished", "penalized", "sanctioned", "restricted",
                "accountsuspended", "cheatingpenalty", "fairplaybanned"
            }
            for _, bs in ipairs(blocked_states) do
                if s:find(bs, 1, true) then return end
            end
            if _origState then pcall(_origState, UID, State, bPure, bSafe, Param) end
        end
        local ban_rpcs = {
            "OnPlayerBanned", "OnPlayerKicked", "OnPlayerSuspended",
            "OnCheatDetected", "OnViolationDetected", "OnSecurityBan",
            "OnFairPlayBan", "OnPermanentBan", "OnTemporaryBan",
            "OnAccountSuspended", "NotifyBanResult", "OnBanNotification",
            "OnPunishmentApplied", "OnPenaltyApplied", "OnSanctionApplied",
            "OnPlayerNetConnectionClosed", "OnPlayerActorChannelError",
            "OnPlayerRPCValidateFailed", "OnShutdownAfterError",
        }
        for _, rpc in ipairs(ban_rpcs) do GC[rpc] = function() end end
        for _, path in ipairs({
            "GameLua.Mod.BaseMod.Client.Security.BanNotificationSubsystem",
            "GameLua.Mod.BaseMod.Client.Security.PunishmentSubsystem",
            "GameLua.Mod.BaseMod.Client.Security.FairPlaySubsystem",
            "GameLua.Mod.BaseMod.Client.AntiCheat.BanProcessSubsystem",
        }) do
            if not package.loaded[path] then
                package.preload[path] = function()
                    return {
                        OnBanReceived = function() end,
                        ProcessBan = function() end,
                        NotifyBan = function() end,
                        ApplyPunishment = function() end,
                        StartBanTimer = function() end,
                    }
                end
            end
        end
    end)
end

local function InitializeBanPacketAbsorber()
    pcall(function()
        if not NetUtil or not NetUtil.SendPacket then return end
        if NetUtil._BanAbsorberActive then return end
        local orig = NetUtil.SendPacket
        local ban_packets = {
            ["BanPlayer"]=1, ["KickPlayer"]=1, ["SuspendPlayer"]=1,
            ["NotifyBan"]=1, ["ApplyPunishment"]=1, ["ReportCheatResult"]=1,
            ["ProcessBanRequest"]=1, ["FairPlayBan"]=1, ["SecurityBan"]=1,
            ["TemporaryBan"]=1, ["PermanentBan"]=1, ["AccountBan"]=1,
            ["CheatPenalty"]=1, ["ViolationPenalty"]=1, ["BanNotification"]=1,
            ["SendBanInfo"]=1, ["BanResultPacket"]=1, ["PunishmentPacket"]=1,
        }
        NetUtil.SendPacket = function(name, ...)
            if ban_packets[name] then return nil end
            return orig(name, ...)
        end
        NetUtil._BanAbsorberActive = true
    end)
end

local function InitializePrintFilter()
    pcall(function()
        if _G._PrintFilterActive then return end
        local orig_print = print
        print = function(...)
            local args = {...}
            for _, v in ipairs(args) do
                local s = tostring(v)
                if s:find("pupg_GohstVIPMOD🔥",1,true) or s:find("ESP",1,true)
                or s:find("Bypass",1,true) or s:find("Aimbot",1,true)
                or s:find("bypass",1,true) or s:find("BYPASS",1,true)
                or s:find("StartBypass",1,true) or s:find("VIP",1,true)
                then return end
            end
            orig_print(...)
        end
        _G._PrintFilterActive = true
    end)
end

local function InitializeMetatableShield()
    pcall(function()
        local orig_mt = getmetatable(_G) or {}
        local orig_index = orig_mt.__index
        orig_mt.__index = function(t, k)
            if k == "_pupg_GohstVIPMOD🔥_BYPASS_DONE" or k == "_bypass_active" then return nil end
            if orig_index then return orig_index(t, k) end
            return rawget(t, k)
        end
        setmetatable(_G, orig_mt)
    end)
end

local function InitializeSubsystemTimerKiller()
    pcall(function()
        local subMgr
        pcall(function() subMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr") end)
        if not subMgr then return end
        local timerSubs = {
            "CoronaLabSubsystem", "SwiftHawkSubsystem", "BehaviorScoreSubsystem",
            "ClientDataStatistcsSubsystem", "AFKReportorSubsystem",
            "AntiCheatSubsystem", "IntegrityCheckSubsystem",
            "ClientReportPlayerSubsystem", "DSReportPlayerSubsystem",
            "GameReportSubsystem", "TelemetrySubsystem",
            "OperationalStatsSubsystem", "MD5CheckSubsystem",
        }
        for _, name in ipairs(timerSubs) do
            pcall(function()
                local sub = subMgr:Get(name)
                if not sub then return end
                for _, field in ipairs({
                    "TimerHandle","timer","heartbeatTimer","reportTimer",
                    "scanTimer","checkTimer","uploadTimer","sendTimer",
                    "collectTimer","telemetryTimer","statsTimer"
                }) do
                    if sub[field] then
                        pcall(function()
                            sub:RemoveGameTimer(sub[field])
                            sub[field] = nil
                        end)
                    end
                end
                if sub.OnInit then sub.OnInit = function() end end
                if sub.StartTimer then sub.StartTimer = function() end end
                if sub.RestartTimer then sub.RestartTimer = function() end end
            end)
        end
    end)
end

_G.StartBypass_VIP_v3 = function()
    if not (_G.LexusConfig and _G.LexusConfig.BypassEnable) then return end
    pcall(function()
        InitializeSLUABypass()
        InitializeMD5Bypass()
        InitializeSkinBypass()
        InitializeLogBlocker()
        InitializeScannerBlocker()
        InitializeReplayTelemetryBlocker()
        InitializeReportFlowBlocker()
        InitializePlayerSecurityBypass()
        InitializeClientFlowBypass()
        InitializeSwiftHawkBypass()
        InitializeCoronaLabBypass()
        InitializeModifierExceptionBypass()
        InitializeSimulateCharacterLocationBypass()
        InitializeShootVerificationBypass()
        InitializeNetworkPacketBlock()
        InitializeHiggsBosonBypass()
        InitializeAntiCheatHooks()
        InitializeAntiReport()
        InitializeGameplayBypass()
        InitializeKillAllSubsystems()
        InitializeOperationalStatsBypass()
        InitializeFinalProtection()
        InitializeDebugHookRemoval()
        InitializeDSStateBanFilter()
        InitializeBanPacketAbsorber()
        InitializePrintFilter()
        InitializeMetatableShield()
        InitializeSubsystemTimerKiller()
    end)
end

pcall(function()
    local SystemLib = import("KismetSystemLibrary")
    if SystemLib and not _G.FakeHWID_Hooked then
        _G.Original_GetDeviceId = SystemLib.GetDeviceId
        SystemLib.GetDeviceId = function(...)
            if _G.LexusConfig and _G.LexusConfig.FakeHWID then
                if not _G.FakeHWID_String then
                    local chars = "0123456789abcdef"
                    local hwid = ""
                    for i = 1, 32 do hwid = hwid .. chars:sub(math.random(1, 16), math.random(1, 16)) end
                    _G.FakeHWID_String = hwid
                end
                return _G.FakeHWID_String
            end
            if _G.Original_GetDeviceId then return _G.Original_GetDeviceId(...) end
            return "UNKNOWN"
        end
        _G.FakeHWID_Hooked = true
    end
end)

_G.GetOriginalHWID = function()
    if _G.Original_GetDeviceId then return tostring(_G.Original_GetDeviceId()) end
    local SystemLib = import("KismetSystemLibrary")
    if SystemLib and type(SystemLib.GetDeviceId) == "function" then return tostring(SystemLib.GetDeviceId()) end
    return "UNKNOWN_DEVICE"
end

local function ShowActivationPopup()
    if _G.ActivationPopupShown then return end
    _G.ActivationPopupShown = true
    pcall(function()
        local Msg = require("client.slua.logic.common.logic_common_msg_box")
        if Msg and Msg.Show then
            Msg.Show(1, "Hello", "تم تفعيل ملف المطور جوكس  @J_O_7_3.",
                function() end, function() end, "OK", "")
        end
    end)
end

pcall(function()
    local ticker = require("common.time_ticker")
    if ticker and ticker.AddTimerOnce then ticker.AddTimerOnce(3.0, ShowActivationPopup) end
end)

_G.BaseAttachToIndex = {
    [201010]=1, [201005]=1, [201004]=1, [201009]=2, [201003]=2, [201002]=2, 
    [201011]=3, [201007]=3, [201006]=3, [204012]=4, [204005]=4, [204008]=4, 
    [204011]=5, [204004]=5, [204007]=5, [204013]=6, [204006]=6, [204009]=6, 
    [203001]=7, [203002]=8, [203003]=9, [203014]=10, [203004]=11, [203015]=12, [203005]=13, 
    [202002]=14, [202001]=15, [202004]=16, [202005]=17, [202007]=18, [202006]=19, 
    [205002]=20, [205003]=20, [205001]=20, [203018]=21, [204014]=22 
}

_G.VIP_Attachments = {
    [1101004236]={1010042307,1010042306,1010042308,1010042304,1010042300,1010042305,1010042299,1010042298,1010042297,1010042296,1010042295,1010042294,0,1010042314,1010042309,1010042316,1010042317,1010042318,1010042310,1010042315,1010042319,0},
    [1101001116]={1010011106,1010011107,1010011108,0,1010011109,1010011112,1010011105,1010011104,1010011103,0,1010011102,0,0,0,0,0,0,0,0,0,0,0},
    [1101001128]={1010011232,1010011233,1010011234,1010011228,1010011227,1010011229,1010011226,1010011225,1010011224,1010011223,1010011222,0,0,0,0,0,0,0,0,0,0,0},
    [1101001154]={1010011487,1010011488,1010011489,1010011493,1010011490,1010011494,1010011486,1010011485,1010011484,1010011483,1010011482,1010011497,0,0,0,0,0,0,0,0,1010011498,0},
    [1101001174]={1010011667,1010011668,1010011669,1010011673,1010011670,1010011674,1010011666,1010011665,1010011664,1010011663,1010011662,0,0,0,0,0,0,0,0,0,0,0},
    [1101001213]={1010012067,1010012068,1010012069,1010012072,1010012070,1010012073,1010012066,1010012065,1010012064,1010012063,1010012062,0,0,0,0,0,0,0,0,0,1010012074,0},
    [1101001231]={1010012267,1010012268,1010012269,1010012273,1010012272,1010012274,1010012266,1010012265,1010012264,1010012263,1010012262,1010012075,0,0,0,0,0,0,0,0,1010012275,0},
    [1101001242]={1010012357,1010012358,1010012359,1010012363,1010012362,1010012364,1010012356,1010012355,1010012354,1010012353,1010012352,1010012276,0,0,0,0,0,0,0,0,1010012365,0},
    [1101001249]={1010012437,1010012438,1010012439,1010012443,1010012442,1010012444,1010012436,1010012435,1010012434,1010012433,1010012432,1010012366,0,0,0,0,0,0,0,0,1010012445,0},
    [1101001256]={1010012588,1010012589,1010012590,1010012593,1010012592,1010012594,1010012587,1010012586,1010012585,1010012584,1010012583,1010012582,0,0,0,0,0,0,0,0,1010012595,0},
    [1101001265]={1010012698,1010012699,1010012700,1010012703,1010012702,1010012704,1010012697,1010012696,1010012695,1010012694,1010012693,1010012692,0,0,0,0,0,0,0,0,1010012705,0},
    [1101001276]={1010012698,1010012699,1010012700,1010012703,1010012702,1010012704,1010012697,1010012696,1010012695,1010012694,1010012693,1010012692,0,0,0,0,0,0,0,0,1010012705,0},
    [1101002029]={1010020249,1010020250,1010020255,1010020247,1010020246,1010020248,1010020240,1010020239,1010020238,1010020237,1010020236,1010020235,0,0,0,0,0,0,0,1010020257,1010020256,1010020258},
    [1101002056]={1010020519,0,0,1010020517,1010020516,1010020518,1010020500,1010020509,1010020508,1010020507,1010020506,1010020505,0,0,0,0,0,0,0,0,0,0},
    [1101002081]={1010020768,1010020769,1010020770,1010020766,1010020760,1010020767,1010020759,1010020758,1010020757,1010020756,1010020755,1010020776,0,0,0,0,0,0,0,1010020775,1010020777,1010020778},
    [1101003070]={1010030654,1010030653,1010030655,1010030649,1010030648,1010030650,1010030647,1010030646,1010030645,1010030644,1010030643,1010030642,0,1010030658,1010030656,1010030660,1010030662,1010030659,1010030657,0,1010030663,0},
    [1101003080]={1010030754,1010030753,1010030755,1010030749,1010030748,1010030750,1010030747,1010030746,1010030745,1010030744,1010030743,1010030742,0,1010030758,1010030756,1010030760,1010030762,1010030759,1010030757,0,1010030763,0},
    [1101003099]={1010030943,1010030944,1010030945,1010030939,1010030938,1010030942,1010030937,1010030936,1010030935,1010030934,1010030933,1010030932,0,1010030947,1010030946,1010030948,1010030949,1010030953,1010030952,0,1010030955,0},
    [1101003119]={1010031139,1010031140,1010031142,1010031138,1010031137,1010031146,1010031136,1010031135,1010031134,1010031133,1010031132,0,0,1010031144,1010031143,0,0,0,1010031145,0,0,0},
    [1101003146]={1010031229,1010031230,1010031237,1010031228,1010031227,1010031242,1010031226,1010031225,1010031224,1010031223,1010031222,0,0,1010031239,1010031238,0,0,0,1010031240,0,0,0},
    [1101003167]={1010031609,1010031610,1010031613,1010031608,1010031607,1010031617,1010031606,1010031605,1010031604,1010031603,1010031602,1010031618,0,1010031615,1010031614,1010031620,1010031622,1010031619,1010031616,0,1010031623,0},
    [1101003181]={1010031765,1010031764,1010031766,1010031759,1010031758,1010031763,1010031757,1010031756,1010031755,1010031754,1010031753,1010031752,0,1010031769,1010031767,1010031773,1010031774,1010031772,1010031768,0,1010031775,0},
    [1101003195]={1010031912,1010031911,1010031913,1010031908,1010031907,1010031909,1010031906,1010031905,1010031904,1010031903,1010031902,1010031901,0,1010031916,1010031914,1010031918,1010031919,1010031917,1010031915,0,1010031921,0},
    [1101003208]={1010032034,1010032033,1010032045,1010032029,1010032028,1010032032,1010032027,1010032026,1010032025,1010032024,1010032023,1010032022,0,1010032038,1010032036,1010032042,1010032043,1010032039,1010032037,0,1010032044,0},
    [1101004046]={1010040474,1010040475,1010040476,1010040472,1010040471,1010040473,1010040470,1010040469,1010040468,1010040467,1010040466,1010040481,0,1010040479,1010040477,1010040482,1010040483,1010040484,1010040478,1010040480,1010040485,0},
    [1101004062]={1010040578,1010040577,1010040579,1010040575,1010040570,1010040576,1010040569,1010040568,1010040567,1010040566,1010040565,1010040564,0,1010040585,1010040580,1010040587,1010040588,1010040589,1010040584,1010040586,1010040590,1010040594},
    [1101004098]={1010040924,1010040926,1010040925,0,1010040937,1010040938,1010040935,1010040934,1010040929,1010040928,1010040927,0,0,1010040939,1010040945,0,0,0,1010040944,1010040936,0,0},
    [1101004138]={1010041136,1010041137,1010041138,1010041134,1010041129,1010041135,1010041128,1010041127,1010041126,1010041125,1010041124,0,0,1010041145,1010041139,0,0,0,1010041144,1010041146,0,0},
    [1101004163]={1010041570,1010041574,1010041575,1010041568,1010041567,1010041569,1010041566,1010041565,1010041564,1010041560,1010041554,0,0,1010041578,1010041576,0,0,0,1010041577,1010041579,0,0},
    [1101004201]={1010041956,1010041957,1010041958,1010041950,1010041949,1010041955,1010041948,1010041947,1010041946,1010041945,1010041944,1010041967,0,1010041965,1010041959,0,0,0,1010041960,1010041966,0,0},
    [1101004209]={1010042038,1010042037,1010042039,1010042035,1010042034,1010042036,1010042029,1010042028,1010042027,1010042026,1010042025,1010042024,0,1010042046,1010042044,1010042048,1010042049,1010042054,1010042045,1010042047,1010042055,0},
    [1101004218]={1010042128,1010042127,1010042129,1010042125,1010042124,1010042126,1010042119,1010042118,1010042117,1010042116,1010042115,1010042114,0,1010042136,1010042134,1010042138,1010042139,1010042144,1010042135,1010042137,1010042145,0},
    [1101004226]={1010042238,1010042237,1010042239,1010042235,1010042234,1010042236,1010042233,1010042232,1010042231,1010042219,1010042218,1010042217,0,1010042243,1010042241,1010042245,1010042246,1010042247,1010042242,1010042244,1010042248,0},
    [1101004246]={1010042406,1010042407,1010042408,1010042404,1010042400,1010042405,1010042399,1010042398,1010042397,1010042396,1010042395,1010042394,0,1010042414,1010042409,1010042416,1010042417,1010042418,1010042410,1010042415,1010042419,1010042420},
    [1101005038]={0,0,1010050327,1010050329,1010050328,1010050330,1010050326,1010050325,1010050324,1010050323,1010050322,1010050334,0,0,0,0,0,0,0,0,0,0},
    [1101005052]={0,0,1010050467,1010050469,1010050468,1010050470,1010050466,1010050465,1010050464,1010050463,1010050462,1010050473,0,0,0,0,0,0,0,0,0,0},
    [1101005098]={0,0,1010050928,1010050930,1010050929,1010050932,1010050927,1010050926,1010050925,1010050924,1010050923,1010050922,0,0,0,0,0,0,0,0,0,0},
    [1101006062]={1010060573,1010060572,1010060574,1010060564,1010060563,1010060571,1010060562,1010060561,1010060554,1010060553,1010060552,1010060551,0,1010060583,1010060581,1010060591,1010060592,1010060584,1010060582,0,1010060593,0},
    [1101006075]={1010060702,1010060701,1010060703,1010060698,1010060697,1010060699,1010060696,1010060695,1010060694,1010060693,1010060692,1010060691,0,1010060706,1010060704,1010060708,1010060709,1010060707,1010060705,0,1010060711,0},
    [1101006085]={1010060796,1010060795,1010060797,1010060793,1010060789,1010060794,1010060788,1010060787,1010060786,1010060785,1010060784,1010060783,0,1010060800,1010060798,1010060804,1010060805,1010060803,1010060799,0,1010060806,0},
    [1101007046]={1010070410,1010070413,1010070414,1010070408,1010070407,1010070409,1010070406,1010070405,1010070404,1010070403,1010070402,1010070418,0,1010070417,1010070415,1010070420,1010070422,1010070419,1010070416,0,1010070423,0},
    [1101007062]={1010070579,1010070578,1010070581,1010070576,1010070575,1010070577,1010070574,1010070573,1010070572,1010070571,1010070569,1010070568,0,1010070584,1010070582,1010070585,1010070586,1010070587,1010070583,0,1010070588,0},
    [1101007071]={1010070663,1010070662,1010070664,1010070659,1010070658,1010070660,1010070657,1010070656,1010070655,1010070654,1010070653,1010070652,0,1010070667,1010070665,1010070668,1010070669,1010070670,1010070666,0,1010070672,0},
    [1101008051]={1010080463,1010080464,1010080465,1010080459,1010080458,1010080462,1010080457,1010080456,1010080455,1010080454,1010080453,1010080452,0,1010080467,1010080466,1010080468,1010080469,1010080473,1010080472,0,1010080475,0},
    [1101008061]={1010080563,1010080564,1010080565,1010080559,1010080558,1010080562,1010080557,1010080556,1010080555,1010080554,1010080553,0,0,1010080567,1010080566,0,0,0,1010080572,0,0,0},
    [1101008070]={1010080609,1010080612,1010080613,1010080608,1010080607,1010080617,1010080606,1010080605,1010080604,1010080603,1010080602,0,0,1010080615,1010080614,0,0,0,1010080616,0,0,0},
    [1101008081]={1010080740,1010080743,1010080745,1010080738,1010080737,1010080739,1010080736,1010080735,1010080734,1010080733,1010080732,1010080748,0,1010080747,1010080746,1010080750,1010080752,1010080749,1010080744,0,1010080753,0},
    [1101008104]={1010080980,1010080982,1010080984,1010080978,1010080977,1010080979,1010080976,1010080975,1010080974,1010080973,1010080972,1010080992,0,1010080986,1010080985,1010080989,1010080987,1010080993,1010080983,0,1010080988,0},
    [1101008116]={1010081110,1010081112,1010081114,1010081108,1010081107,1010081109,1010081106,1010081105,1010081104,1010081103,1010081102,0,0,1010081116,1010081115,0,0,0,1010081113,0,0,0},
    [1101008126]={1010081210,1010081225,1010081226,1010081208,1010081207,1010081209,1010081206,1010081205,1010081204,1010081203,1010081202,1010081218,0,1010081217,1010081216,1010081219,1010081220,1010081222,1010081214,1010081228,1010081227,1010081229},
    [1101008136]={1010081314,1010081315,1010081316,1010081312,1010081308,1010081313,1010081307,1010081306,1010081305,1010081304,1010081303,1010081302,0,1010081318,1010081317,1010081322,1010081323,1010081325,1010081324,0,1010081326,0},
    [1101008146]={1010081401,1010081402,1010081403,1010081398,1010081397,1010081399,1010081396,1010081395,1010081394,1010081393,1010081392,1010081391,0,1010081405,1010081404,1010081406,1010081407,1010081409,1010081408,0,1010081411,0},
    [1101008154]={1010081531,1010081532,1010081533,1010081528,1010081527,1010081529,1010081526,1010081525,1010081524,1010081523,1010081522,1010081521,0,1010081541,1010081534,1010081542,1010081543,1010081545,1010081544,0,1010081546,0},
    [1101008163]={1010081582,1010081583,1010081584,1010081579,1010081578,1010081580,1010081577,1010081576,1010081575,1010081574,1010081573,1010081572,0,1010081586,1010081585,1010081587,1010081588,1010081590,1010081589,0,1010081592,0},
    [1101012033]={1010120284,1010120285,1010120286,1010120280,1010120279,1010120283,1010120278,1010120277,1010120276,1010120275,1010120274,1010120273,0,0,0,0,0,0,0,0,1010120287,0},
    [1101100012]={1011000066,1011000067,1011000068,0,0,0,1011000058,1011000057,1011000056,1011000055,1011000054,1011000053,0,0,0,0,0,0,0,0,1011000073,0},
    [1101102007]={1011010025,1011010024,1011010026,1011010020,1011010019,1011010023,1011010018,1011010017,1011010016,1011010015,1011010014,1011010013,0,0,0,0,0,0,0,0,1011010027,0},
    [1101102017]={1011020027,1011020028,1011020029,1011020025,1011020024,1011020026,1011020019,1011020018,1011020017,1011020016,1011020015,1011020014,0,1011020036,1011020034,1011020038,1011020039,1011020044,1011020035,1011020037,1011020045,1011020047},
    [1101102025]={1011020127,1011020128,1011020129,1011020125,1011020124,1011020126,1011020119,1011020118,1011020117,1011020116,1011020115,1011020114,0,1011020136,1011020134,1011020138,1011020139,1011020144,1011020135,1011020137,1011020145,0},
    [1101102041]={1011020214,1011020215,1011020216,1011020212,1011020211,1011020213,1011020209,1011020208,1011020207,1011020206,1011020205,1011020204,0,1011020219,1011020217,1011020222,1011020223,1011020224,1011020218,1011020221,1011020225,1011020229},
    [1101102049]={1011020356,1011020357,1011020358,1011020354,1011020350,1011020355,1011020349,1011020348,1011020347,1011020346,1011020345,1011020344,0,1011020364,1011020359,1011020366,1011020367,1011020368,1011020360,1011020365,1011020369,1011020370},
    [1101101007]={1011020436,1011020437,1011020438,1011020434,1011020430,1011020435,1011020429,1011020428,1011020427,1011020426,1011020425,1011020424,0,1011020444,1011020439,1011020446,1011020447,1011020448,1011020440,1011020445,1011020449,1011020450},
    [1102001120]={1020011137,1020011138,1020011139,1020011135,1020011134,1020011136,1020011133,1020011132,0,0,0,0,0,0,0,0,0,0,0,1020011142,0,0},
    [1102001130]={1020011247,1020011248,1020011249,1020011245,1020011244,1020011246,1020011243,1020011242,0,0,0,0,0,0,0,0,0,0,0,1020011250,0,0},
    [1102002043]={1020020372,1020020374,1020020373,1020020383,1020020380,1020020384,1020020379,1020020378,1020020377,1020020376,1020020375,1020020388,0,1020020385,1020020387,0,0,0,1020020386,0,0,0},
    [1102002061]={1020020552,1020020554,1020020553,1020020563,1020020562,1020020564,1020020559,1020020558,1020020557,1020020556,1020020555,1020020578,0,1020020565,1020020567,1020020573,1020020574,1020020572,1020020566,0,1020020569,0},
    [1102002136]={1020021314,1020021313,1020021315,1020021309,1020021308,1020021312,1020021307,1020021306,1020021305,1020021304,1020021303,1020021302,0,1020021318,1020021316,1020021323,1020021324,1020021322,1020021317,0,1020021325,0},
    [1102002424]={1020024193,1020024192,1020024194,1020024189,1020024188,1020024190,1020024187,1020024186,1020024185,1020024184,1020024183,1020024182,0,1020024197,1020024195,1020024199,1020024200,1020024198,1020024196,0,1020024202,0},
    [1102003080]={1020030755,1020030756,1020030758,0,1020030749,1020030754,1020030748,1020030747,1020030746,1020030745,1020030744,1020030764,0,1020030760,0,1020030759,1020030757,0,0,1020030765,0,0},
    [1102003100]={1020030956,1020030957,1020030958,1020030954,1020030950,1020030955,1020030949,1020030948,1020030947,1020030946,1020030945,1020030944,0,1020030964,0,1020030960,1020030959,1020030965,0,1020030967,1020030966,1020030968},
    [1102005064]={1020050588,1020050589,1020050590,0,0,0,1020050587,1020050586,1020050585,1020050584,1020050583,1020050582,0,0,0,0,0,0,0,0,1020050592,0},
    [1103001101]={1030010954,1030010955,1030010956,0,0,0,0,0,0,0,1030010953,1030010952,1030010951,0,0,0,0,0,0,1030010957,0,1030010958},
    [1103001146]={1030011344,1030011345,1030011346,0,0,0,0,0,0,0,1030011343,1030011342,1030011341,0,0,0,0,0,0,1030011347,0,1030011348},
    [1103001154]={1030011484,1030011485,1030011486,0,0,0,0,0,0,0,1030011483,1030011482,1030011481,0,0,0,0,0,0,1030011487,0,1030011488},
    [1103001179]={1030011738,1030011739,1030011741,0,0,0,1030011737,1030011736,1030011735,1030011734,1030011733,1030011732,1030011731,0,0,0,0,0,0,1030011742,1030011743,1030011744},
    [1103001191]={1030011858,1030011859,1030011861,0,0,0,1030011857,1030011856,1030011855,1030011854,1030011853,1030011852,1030011851,0,0,0,0,0,0,1030011862,1030011863,1030011864},
    [1103001202]={1030011948,1030011949,1030011950,0,0,0,1030011947,1030011946,1030011945,1030011944,1030011943,1030011942,1030011941,0,0,0,0,0,0,1030011951,1030011952,1030011953},
    [1103002030]={1030020245,1030020246,1030020247,1030020252,1030020249,1030020253,1030020258,1030020257,1030020256,1030020255,1030020244,1030020243,1030020242,0,0,0,0,0,0,1030020248,0,0},
    [1103002059]={1030020544,1030020545,1030020546,1030020542,1030020539,1030020543,1030020538,1030020537,1030020536,1030020535,1030020534,1030020533,1030020532,0,0,0,0,0,0,1030020547,1030020548,0},
    [1103002087]={1030020824,1030020825,1030020826,0,0,0,1030020818,1030020817,1030020816,1030020815,1030020814,1030020813,1030020812,0,0,0,0,0,0,1030020827,1030020828,0},
    [1103002106]={1030021009,1030021010,1030021012,1030021015,1030021014,1030021016,1030021008,1030021007,1030021006,1030021005,1030021004,1030021003,1030021002,0,0,0,0,0,0,1030021013,1030021017,0},
    [1103002113]={1030021079,1030021080,1030021082,1030021085,1030021084,1030021086,1030021078,1030021077,1030021076,1030021075,1030021074,1030021073,1030021072,0,0,0,0,0,0,1030021083,1030021087,0},
    [1103003022]={1030030165,1030030166,1030030167,1030030172,1030030169,1030030173,0,0,0,0,1030030164,1030030163,1030030162,0,0,0,0,0,0,0,0,0},
    [1103003030]={1030030256,1030030257,1030030258,1030030254,1030030253,1030030255,1030030248,1030030247,1030030246,1030030245,1030030244,1030030243,1030030242,0,0,0,0,0,0,1030030259,1030030249,0},
    [1103003042]={1030030374,1030030375,1030030376,1030030372,1030030369,1030030373,0,0,0,0,1030030364,1030030363,1030030362,0,0,0,0,0,0,1030030377,0,0},
    [1103003051]={1030030458,1030030459,1030030460,1030030456,1030030455,1030030457,0,0,0,0,1030030454,1030030453,1030030452,0,0,0,0,0,0,1030030463,0,0},
    [1103003062]={1030030568,1030030569,1030030570,1030030566,1030030565,1030030567,0,0,0,0,1030030564,1030030563,1030030562,0,0,0,0,0,0,1030030572,0,0},
    [1103003079]={1030030744,1030030745,1030030746,1030030742,1030030740,1030030743,1030030738,1030030737,1030030736,1030030735,1030030734,1030030733,1030030732,0,0,0,0,0,0,1030030747,1030030739,0},
    [1103003087]={1030030825,1030030826,1030030827,1030030823,1030030824,1030030824,1030030818,1030030817,1030030816,1030030815,1030030814,1030030813,1030030812,0,0,0,0,0,0,1030030828,1030030819,0},
    [1103004037]={1030040315,1030040316,1030040317,1030040325,1030040324,1030040323,0,0,0,0,1030040314,1030040313,1030040312,1030040327,1030040326,0,0,0,1030040328,1030040329,0,0},
    [1103006030]={1030060245,1030060246,1030060247,0,1030060253,1030060252,0,0,0,0,1030060244,1030060243,1030060242,0,0,0,0,0,0,0,0,0},
    [1103007028]={1030070233,1030070234,1030070235,1030070226,1030070225,1030070227,1030070218,1030070217,1030070216,1030070215,1030070214,1030070213,1030070212,0,0,0,0,0,0,1030070236,1030070219,0},
    [1103012010]={0,0,0,0,0,0,1030120038,1030120037,1030120036,1030120035,1030120034,1030120033,1030120032,0,0,0,0,0,0,0,0,0},
    [1103012019]={0,0,0,0,0,0,1030120138,1030120137,1030120136,1030120135,1030120134,1030120133,1030120132,0,0,0,0,0,0,0,0,0},
    [1103012031]={0,0,0,0,0,0,1030120258,1030120257,1030120256,1030120255,1030120254,1030120253,1030120252,0,0,0,0,0,0,0,0,0},
    [1103012039]={0,0,0,0,0,0,1030120339,1030120338,1030120337,1030120336,1030120335,1030120334,1030120333,0,0,0,0,0,0,0,0,0},
    [1103102007]={1031020026,1031020027,1031020028,1031020024,1031020023,1031020025,1031020019,1031020018,1031020017,1031020016,1031020015,1031020014,1031020013,0,0,0,0,0,0,1031020029,0,0},
    [1105001034]={0,0,0,0,1050010287,1050010289,1050010286,1050010285,1050010284,1050010283,1050010282,0,0,0,0,0,0,0,0,1050010292,0,0},
    [1105001048]={0,0,0,1050010429,1050010428,1050010434,1050010427,1050010426,1050010425,1050010424,1050010423,0,0,0,0,0,0,0,0,1050010435,0,1050010436},
    [1105001069]={0,0,0,1050010639,1050010638,1050010640,1050010637,1050010636,1050010635,1050010634,1050010633,1050010645,0,0,0,0,0,0,0,1050010643,1050010646,1050010644},
    [1105002091]={0,0,0,0,0,0,1050020847,1050020846,1050020845,1050020844,1050020843,1050020842,0,0,0,0,0,0,0,0,0,1050020848},
    [1105010019]={0,0,0,0,0,0,1050100144,1050100143,1050100142,1050100141,1050100139,1050100138,0,0,0,0,0,0,0,0,0,0},
    [1101006098] = {1010060925,1010060926,1010060927,1010060919,0,1010060924,1010060918,1010060917,1010060916,1010060915,1010060914,1010060913,0,1010060930,1010060928,1010060929,1010060935,1010060934,1010060933,0,1010060936,0},
    [1101006106] = {1010061004,1010061005,1010061006,1010060999,1010061000,1010061003,1010060998,1010060997,1010060996,1010060995,1010060994,1010060993,0,1010061009,1010061007,1010061008,1010061014,1010061013,1010061010,0,1010061015,0},
}
local F = {}
local DEBUG = false  
function F.log(...)
    if DEBUG then print("[AddOutfit]", ...) end
end

local MATCH_CONFIG = {
    outfitRes = 0,        
    hatRes    = 0,        
    maskRes   = 0,
    glassRes  = 0,
    tshirtRes = 0,        
    pantsRes  = 0,        
    shoesRes  = 0,        
    bagRes    = 0,        
    helmetRes = 0,        
    weaponSkins = {},
}

local ITEMS = {

    703029, 703044, 703046, 703048, 1400010, 1400062, 1400070, 1400083, 1400100, 1400106,
    1400112, 1400117, 1400134, 1407917, 1400170, 1400172, 1400173, 1400174, 1400175, 1400177,
    1400179, 1400180, 1400228, 1400231, 1400233, 1400236, 1400237, 1400238, 1400242, 1400244,
    202408070, 202408071, 202408072, 202408073, 202408074, 202408075, 1407905, 1407906, 1407907, 1407908,
    1407909, 1407910, 1407911, 1407912, 1407913, 1407914, 1407915, 1407916, 1410585, 1101004163,
    1101004201, 1101004209, 1101004218, 1101004226, 1101004236, 1101004246, 1101004046, 1101004062, 1101004078, 1101004086,
    1101004098, 1101004138, 1101001174, 1101001213, 1101001242, 1101001265, 1101001276, 1101001063, 1101001089, 1101001103,
    1101001116, 1101001128, 1101001143, 1101001154, 1101001231, 1101001249, 1101001256, 1101001042, 1101001068, 1101002156,
    1101002149, 1101002142, 1101002133, 1101002125, 1101002110, 1101002117, 1101002103, 1101002081, 1101002068, 1101002056,
    1101002029, 1101003146, 1101003167, 1101003227, 1101003057, 1101003070, 1101003080, 1101003099, 1101003119, 1101003188,
    1101003195, 1101003208, 1101003219, 1101003173, 1101003212, 1101008081, 1101008104, 1101008146, 1101008154, 1101008051,
    1101008061, 1101008070, 1101008116, 1101008126, 1101008136, 1101008163, 1101008026, 1101008036, 1101006062, 1101006085,
    1101006075, 1101006033, 1101006044, 1101006067, 1101005038, 1101005052, 1101005098, 1101005019, 1101005025, 1101005043,
    1101005082, 1101005090, 1101005105, 1101007046, 1101007062, 1101007071, 1101007025, 1101007036, 1101007079, 1101009019,
    1101010029, 1101012033, 1101012009, 1101012018, 1101012024, 1101100012, 1101100018, 1101101007, 1101102025, 1101102041,
    1101102049, 1101102007, 1101102017, 1101102032, 1102001120, 1102001130, 1102001024, 1102001036, 1102004048, 1102004034,
    1102004018, 1102001058, 1102001069, 1102001089, 1102001103, 1102001102, 1102002438, 1102002446, 1102002043, 1102002061,
    1102002136, 1102002424, 1102002053, 1102002070, 1102002090, 1102002112, 1102002117, 1102002129, 1102002143, 1102003080,
    1102003100, 1102003020, 1102003031, 1102003039, 1102003052, 1102003065, 1102003072, 1102003090, 1102005064, 1102005007,
    1102005020, 1102005041, 1102005052, 1102005057, 1102005072, 1102005078, 1102007019, 1102007022, 1102105012, 1102105028,
    1102105018, 1103001202, 1103001060, 1103001079, 1103001101, 1103001129, 1103001146, 1103001154, 1103001179, 1103001191,
    1103001085, 1103001160, 1103001183, 1103002030, 1103002059, 1103002087, 1103002106, 1103002156, 1103002049, 1103002047,
    1103002094, 1103003022, 1103003030, 1103003042, 1103003051, 1103003062, 1103003079, 1103003087, 1103003099, 1103003092,
    1103004037, 1103004046, 1103004058, 1103004080, 1103004087, 1103005024, 1103005048, 1103009022, 1103009037, 1103009051,
    1103009042, 1103006030, 1103006046, 1103006058, 1103006063, 1103006075, 1103007028, 1103007020, 1103007038, 1103007043,
    1103012010, 1103012019, 1103012031, 1103012039, 1103012024, 1103100007, 1103102007, 1103103007, 1104001035, 1104002022,
    1104002049, 1104003026, 1104003037, 1104003046, 1104004035, 1104004041, 1104004051, 1104004024, 1104102004, 1105001034,
    1105001048, 1105001069, 1105001020, 1105001054, 1105001062, 1105001075, 1105002091, 1105002018, 1105002035, 1105002058,
    1105002063, 1105002071, 1105002076, 1105002083, 1105002096, 1105010019, 1105010008, 1105010026, 1106008013, 1106008022,
    1106011008, 1106011003, 1107001018, 1107098003, 1108001057, 1108001064, 1108001069, 1108001081, 1108001085, 1108001098,
    1108001104, 1108002059, 1108004125, 1108004160, 1108004145, 1108004283, 1108004337, 1108004356, 1108004365, 1108004377,
    1108004416, 1108005050, 1961007, 1961010, 1961012, 1961013, 1961014, 1961015, 1961147, 1961148,
    1961149, 1907054, 1907058, 1907059, 1961016, 1961017, 1961018, 1961029, 1961030, 1961031,
    1961032, 1903074, 1903075, 1903076, 1961020, 1961021, 1961024, 1961025, 1961144, 1961145,
    1903079, 1903080, 1908066, 1908067, 1961041, 1961042, 1961043, 1915099, 1961044, 1961045,
    1961046, 1961047, 1961151, 1961152, 1915017, 1915018, 1961153, 1961048, 1961049, 1915005,
    1915006, 1915007, 1908084, 1908085, 1961051, 1961052, 1961053, 1961054, 1961055, 1961056,
    1961057, 1961137, 1961138, 1961139, 1903200, 1903201, 1908094, 1908095, 1915008, 1915009,
    1961038, 1961039, 1961040, 1908075, 1908076, 1908077, 1908078, 1961036, 1961037, 1961050,
    1961136, 1961150, 1903088, 1903089, 1903090, 1903189, 1903190, 1908086, 1908088, 1908089,
    1908188, 1908189, 1961062, 1961063, 1961064, 1903218, 1903219, 1908108, 1908109, 1915021,
    1915022, 1961058, 1961059, 1903210, 1903211, 1961068, 1961069, 1961060, 1961061, 1961065,
    1961066, 1961067, 1903220, 1903221, 1903222, 1903223, 1961140, 1961141, 1961142, 1961143,
    1903071, 1903072, 1903073, 1901028, 1901076, 1901075, 1901074, 1901073, 1901018, 1901027,
    1901047, 1901066, 1901089, 1901092, 1901093, 1901108, 1901070, 1901090, 1401000, 1401001,
    1401002, 1401003, 1401005, 1401006, 1401007, 1401008, 1401009, 1401010, 1401011, 1401012,
    1401013, 1401014, 1401015, 1401016, 1401017, 1401018, 1401019, 1401020, 1401021, 1401022,
    1401023, 1401024, 1401025, 1401026, 1401027, 1401028, 1401029, 1401031, 1401032, 1401033,
    1401034, 1401035, 1401036, 1401037, 1401038, 1401039, 1401040, 1401041, 1401043, 1401044,
    1401045, 1401046, 1401047, 1401048, 1401050, 1401051, 1401052, 1401053, 1401054, 1401055,
    1401056, 1401057, 1401059, 1401060, 1401061, 1401062, 1401063, 1401064, 1401065, 1401066,
    1401067, 1401068, 1401071, 1401072, 1401074, 1401085, 1401086, 1401087, 1401088, 1401089,
    1401090, 1401091, 1401092, 1401094, 1401095, 1401096, 1401097, 1401098, 1401100, 1401102,
    1401103, 1401104, 1401106, 1401107, 1401108, 1401109, 1401111, 1401112, 1401113, 1401115,
    1401117, 1401119, 1401122, 1401124, 1401125, 1401127, 1401128, 1401129, 1401130, 1401131,
    1401133, 1401134, 1401135, 1401137, 1401138, 1401139, 1401140, 1401141, 1401142, 1401145,
    1401146, 1401147, 1401148, 1401149, 1401150, 1401151, 1401152, 1401153, 1401154, 1401155,
    1401156, 1401157, 1401159, 1401160, 1401161, 1401163, 1401164, 1401165, 1401167, 1401168,
    1401169, 1401170, 1401171, 1401174, 1401177, 1401178, 1401179, 1401181, 1401182, 1401183,
    1401184, 1401186, 1401187, 1401188, 1401189, 1401190, 1401191, 1401192, 1401193, 1401194,
    1401195, 1401196, 1401197, 1401198, 1401200, 1401201, 1401204, 1401205, 1401208, 1401209,
    1401210, 1401212, 1401213, 1401215, 1401216, 1401217, 1401218, 1401219, 1401220, 1401221,
    1401222, 1401223, 1401224, 1401225, 1401227, 1401228, 1401231, 1401232, 1401233, 1401234,
    1401235, 1401236, 1401237, 1401238, 1401239, 1401240, 1401241, 1401242, 1401243, 1401244,
    1401245, 1401246, 1401247, 1401248, 1401249, 1401250, 1401252, 1401254, 1401255, 1401256,
    1401257, 1401258, 1401259, 1401260, 1401261, 1401262, 1401263, 1401264, 1401265, 1401266,
    1401267, 1401268, 1401269, 1401270, 1401271, 1401272, 1401273, 1401274, 1401275, 1401276,
    1401277, 1401278, 1401280, 1401281, 1401282, 1401283, 1401284, 1401285, 1401286, 1401287,
    1401289, 1401290, 1401291, 1401292, 1401294, 1401295, 1401296, 1401298, 1401299, 1401300,
    1401301, 1401302, 1401303, 1401308, 1401309, 1401310, 1401311, 1401312, 1401313, 1401314,
    1401315, 1401316, 1401317, 1401318, 1401319, 1401320, 1401323, 1401324, 1401325, 1401326,
    1401330, 1401332, 1401334, 1401335, 1401336, 1401337, 1401338, 1401339, 1401340, 1401343,
    1401345, 1401346, 1401347, 1401349, 1401351, 1401353, 1401355, 1401356, 1401357, 1401360,
    1401361, 1401362, 1401363, 1401364, 1401365, 1401366, 1401367, 1401368, 1401369, 1401370,
    1401371, 1401372, 1401373, 1401374, 1401375, 1401376, 1401377, 1401378, 1401379, 1401380,
    1401381, 1401382, 1401383, 1401385, 1401386, 1401387, 1401388, 1401389, 1401390, 1401391,
    1401392, 1401393, 1401394, 1401395, 1401396, 1401397, 1401398, 1401399, 1401400, 1401401,
    1401402, 1401403, 1401404, 1401405, 1401406, 1401407, 1401408, 1401409, 1401410, 1401411,
    1401412, 1401413, 1401416, 1401417, 1401418, 1401419, 1401420, 1401421, 1401422, 1401423,
    1401424, 1401425, 1401426, 1401427, 1401428, 1401429, 1401430, 1401431, 1401432, 1401433,
    1401434, 1401435, 1401436, 1401437, 1401438, 1401439, 1401440, 1401441, 1401442, 1401443,
    1401444, 1401445, 1401446, 1401447, 1401448, 1401449, 1401450, 1401451, 1401452, 1401453,
    1401454, 1401455, 1401456, 1401457, 1401458, 1401459, 1401460, 1401461, 1401462, 1401463,
    1401464, 1401465, 1401466, 1401467, 1401468, 1401469, 1401470, 1401471, 1401472, 1401473,
    1401474, 1401475, 1401476, 1401477, 1401478, 1401479, 1401480, 1401481, 1401482, 1401483,
    1401484, 1401485, 1401486, 1401487, 1401488, 1401489, 1401490, 1401491, 1401492, 1401493,
    1401494, 1401495, 1401496, 1401497, 1401498, 1401499, 1401500, 1401511, 1401513, 1401515,
    1401516, 1401517, 1401519, 1401520, 1401521, 1401526, 1401527, 1401528, 1401529, 1401530,
    1401531, 1401532, 1401534, 1401538, 1401540, 1401541, 1401542, 1401543, 1401544, 1401545,
    1401546, 1401547, 1401548, 1401549, 1401551, 1401554, 1401555, 1401556, 1401610, 1401611,
    1401613, 1401615, 1401616, 1401617, 1401618, 1401619, 1401620, 1401621, 1401622, 1401623,
    1401624, 1401625, 1401628, 1401629, 1401811, 1401813, 1401814, 1401815, 1401816, 1401817,
    1401820, 1401822, 1401823, 1401824, 1401826, 1401827, 1401828, 1401829, 1401832, 1401833,
    1401835, 1401836, 1401837, 1401838, 1401839, 1401840, 1401841, 1401842, 1401843, 1401844,
    1401845, 1401846, 4151001, 4151002, 4151003, 4151004, 4151006, 4151010, 4151012, 4151013,
    4151014, 4151015, 4151017, 4151018, 4151019, 4151020, 4151021, 4151022, 4151023, 4151024,
    4151025, 4151026, 4151027, 4151028, 4151029, 4151030, 4151031, 4151032, 4151034, 4151035,
    4151036, 4151037, 4151038, 4151040, 4151041, 4151042, 4151043, 4151044, 4151045, 4151046,
    4151056, 4151057, 4151058, 4151059, 4151060, 4151061, 4151062, 4151063, 4151064, 4151065,
    4151066, 4151067, 4151068, 4151069, 4151070, 4151071, 4151072, 4151073, 4151074, 4151075,
    4151076, 4151077, 4151078, 4151079, 4151080, 4151083, 4151084, 4151085, 4151086, 4151087,
    4151089, 4151090, 4151091, 4151092, 4151093, 4151094, 4151095, 4151096, 4151097, 4151098,
    4151099, 4151103, 4151104, 4151105, 4151106, 4151107, 4151108, 4151109, 4151110, 4151111,
    4151112, 4151113, 4151114, 4151115, 4151117, 4151118, 4151119, 4151120, 4151121, 4151122,
    4151123, 4151124, 4151125, 4151126, 4151127, 4151128, 4151129, 4151130, 4151131, 4151132,
    4151133, 4151134, 4151135, 4151138, 4151139, 4151140, 4151141, 4151142, 4151143, 202408087,
    202408061, 1102001001, 4152031, 4152035, 4152036, 4152037, 4152038, 4152039, 4152041, 4152042,
    4152043, 4152044, 4152045, 4152046, 4152058, 4152059, 4152060, 4152061, 4152063, 4152066,
    4152067, 4152068, 4152069, 4152070, 4152076, 4152077, 4152078, 4152079, 4152080, 4152092,
    4152093, 4152094, 4152095, 4152096, 4152097, 4152098, 4152099, 4152116, 1407895, 1407856,
    1405628, 1406469, 1405870, 1407140, 1407142, 1407141, 1407550, 1406638, 1406641, 1406872,
    1406971, 1407103, 1407219, 1407366, 1407512, 1407625, 1407667, 1407870, 1407871, 1407812,
    1407758, 1407286, 1407329, 1407391, 1407392, 1407387, 1407440, 1406985, 1407470, 1407471,
    1407522, 1407330, 1407523, 1407558, 1407559, 1407572, 1407682, 1407695, 1407696, 1407632,
    1407573, 1406398, 1406399, 1406482, 1406483, 1406555, 1406573, 1406574, 1406656, 1406657,
    1406742, 1406744, 1406789, 1406823, 1406824, 1406897, 1407277, 1406891, 1405623, 1400687,
    1407618, 1406937, 1406938, 1406939, 1406947, 1406948, 1406950, 1406951, 1406952, 1406953,
    1406954, 1407264, 1407265, 1407266, 1407267, 1407268, 1407269, 1407270, 1407271, 1406385,
    1406386, 1406387, 1406388, 1406389, 1407563, 1407565, 1407566, 1407567, 1407568, 1407569,
    1407672, 1407673, 1407674, 1407675, 1407676, 1407677, 1407678, 1407679, 1406132, 1406133,
    1406134, 1406135, 1406161, 1406162, 1406163, 1406164, 1406178, 1406179, 1406180, 1406181,
    1407346, 1407347, 1407348, 1407349, 1407350, 1407745, 1407746, 1407747, 1407748, 1407749,
    1407750, 1407751, 1407826, 1407827, 1407828, 1407829, 1407687, 1407688, 1406648, 1406649,
    1406728, 1406729, 1406730, 1406731, 1407206, 1407401, 1407402, 1407404, 1407405, 1407408,
    1407769, 1407770, 1407771, 1407772, 1407773, 1407794, 1407795, 1407796, 1407798, 1407800,
    1407801, 1407846, 1407848, 1407901, 1407902, 1405160, 1405161, 1405186, 1405662, 1405663,
    1406020, 1406456, 1406568, 1406569, 1406732, 1406733, 1406764, 1400569, 1400650, 1400651,
    1404000, 1404002, 1404003, 1404048, 1404049, 1404050, 1404051, 1404016, 1404017, 1404042,
    1404043, 1404044, 1404045, 1404340, 1403038, 1403064, 402001, 402037, 402043, 402045,
    1400158, 1402005, 1403100, 403010, 403028, 403181, 403182, 403183, 403192, 404006,
    404008, 404013, 404015, 404026, 404028, 404084, 404100, 405001, 405002, 405019,
    405044, 1400013, 1404142, 1404143, 1404218, 1404219, 1404326, 1404327, 1404405, 1404406,
    1404411, 1404412, 1404413, 1404414, 1404426, 1404427, 1404428, 1404508, 1400324, 1400325,
    452001, 452002, 452003, 12201301, 12216101, 12212201, 12219207, 12209001, 12219561, 12210001,
    12219022, 12208801, 12210801, 12200701, 12219242, 12206001, 12205401, 12205201, 12212601, 12205601,
    12219208, 12212001, 12206801, 12209801, 12211401, 12207001, 12211801, 12207901, 12203401, 12204001,
    12201801, 12215601, 12215532, 12213201, 12215529, 12219053, 12204601, 12215701, 12219003, 12219004,
    12219009, 12219216, 1404198, 1410085, 1404366, 1403137, 1410480, 1403028, 40605011, 1404323,
    1406001, 1403002, 1502001183, 1502001194, 1502001093, 1502001305, 1502001320, 1502001105, 1502001364, 1502001373,
    1502001402, 1502001403, 1502001427, 1502001443, 1502001450, 1502001471, 1502001480, 1502001490, 1502001495, 1502001001,
    1502001004, 1502001005, 1502001046, 1502001058, 1502001064, 1502001073, 1502001078, 1502001086, 1502001099, 1502001115,
    1502001133, 1502001145, 1502001154, 1502001175, 1502001230, 1502001248, 1502001264, 1502001276, 1502001294, 1502001301,
    1502001357, 1502001381, 1502001416, 1502001453, 1501001174, 1501002174, 1501003174, 1501001045, 1501002045, 1501003045,
    1501001220, 1501001265, 1501001548, 1501001559, 1501001567, 1501001577, 1501001607, 1501001061, 1501001062, 1501001082,
    1501001112, 1501001133, 1501001243, 1501001273, 1501001304, 1501001331, 1501001340, 1501001376, 1501001400, 1501001463,
    1501001476, 1501001480, 1501001487, 1501001521, 1501001539, 1501001540, 1501001554, 1501001587, 1501001597, 1501001632,
    1501001643, 1501001650, 1501001683, 1501001715, 1501001720, 1501001024, 1501002024, 1501003024, 1501001742, 1501002742,
    1501003742, 1501001058, 1501002058, 1501003058, 1501001726, 1501002726, 1501003726, 1501001287, 1501002287, 1501003287,
    1501001640, 1501002640, 1501003640, 1501001688, 1501002688, 1501003688, 1501003051, 1501002051, 1501001051, 1502001014,
    1502002014, 1502003014, 1502001439, 1502002439, 1502003439, 1502002069, 1502001069, 1502003069, 1502001031, 1502002031,
    1502003031, 1502001363, 1502002363, 1502003363, 1502001023, 1400092, 1400101, 1400122, 1404191, 1405128,
    1405129, 140224445, 1407961, 1407962, 1407963, 19080660, 1407964, 1407965, 1407966, 1407967,
    1407968, 1407969, 1407970, 1407971, 1502001508, 1502002508, 1502003508, 1411134, 1411133, 1411135,
    1403771, 1403770, 1407994, 1407993, 1101006106, 1101006098, 4151145, 1903230, 1903231, 1903232,
    1908117, 1953011, 1953021, 1953012, 1908118, 1908119, 19116002, 19116003, 19116004, 1961070,
    1961071, 1961072, 1961073, 1408045, 1408038, 1407990, 1407922, 1407704, 1400782, 1407614,
    1407276, 1410356, 40605012, 401035, 1916004, 1916005, 1916006, 1408136, 1408143, 1408150,
    1404205, 1410508, 1403498, 1402463, 1402456, 1402162, 1402098, 1402099, 1400317, 1400318,
    1400315, 1400316, 1400314, 1501003772, 1501003771, 615004131, 615004114, 474031, 403034, 403170,
    1400426, 1402218, 1400168, 1400165, 1410299, 1410681, 1405092, 4151160, 1101005115, 1501003057,
    1408161, 1501003042, 1501003073, 1405229, 1405482, 1105001088, 1404423, 1403627, 1404127, 1404164,
    1404134, 1404133, 1404293, 1402834, 1402582, 1402838, 1400374, 1400119, 1400098, 1400225,
    1400053, 402167, 402169, 402162, 402141, 402136, 1102008006, 1501003081, 1501003047, 1501003043,
    1501003041, 1408061, 1408060, 1408016, 1407981, 1407841, 1407825, 1407808, 1407741, 1407735,
    1407734, 1407703, 1407592, 1407354, 1407285, 1407275, 1407211, 1407160, 1407106, 1407062,
    1407048, 1407049, 1407044, 1406977, 1406892, 1406798, 1406790, 1406663, 1406590, 1406198,
    1406189, 1406146, 1405372, 1405366, 1405340, 1405341, 1405279, 1405222, 1405207, 1405132,
    1405127, 1405121, 1405102, 1405090, 1405091, 1400799, 1400778, 1108004473, 1108004474, 1104003053,
    1407483, 1406140, 140562030, 140563830, 1407139, 1405953, 1407034, 1405689, 1405436, 1405608,
    1405435, 1405434, 1405433, 1405375, 1404530, 1404529, 1404456, 1404448, 1404437, 1404245,
    1404244, 1404243, 1404220, 1404185, 1404153, 1404147, 1404145, 1404146, 1404144, 1404092,
    1404053, 1404047, 1400780, 1400708, 1400698, 1400697, 1400680, 1400321, 1400261, 1400138,
    1400136, 1400108, 1400096, 1400095, 1400084, 1400082, 1400054, 1400051, 1400049, 1400012,
    1400008, 1404522, 1404441, 1404425, 1404419, 1404397, 1404302, 1404292, 1404260, 1404240,
    1404249, 1404230, 1404167, 1404152, 1400115, 1400085, 1400052, 1400055, 1400050, 1404151,
    1400371, 1411193, 1411068, 1411030, 1410825, 1410758, 1410597, 1410323, 1404395, 1403691,
    1403146, 1403141, 1403095, 1402708, 1402636, 140070806, 140070802, 140070805, 140070801, 140070804,
    140070803,
}

local INS_BASE = 2000000000
local PKG_SLOT = 3
local MELEE_ID = 108
local HAT_SUB = 401
local MASK_SUB = 402
local OUTFIT_SUB = 403
local PANTS_SUB = 404
local SHOES_SUB = 405
local GLASS_SUB = 407
local GLIDER_SUB = 415      
local GLOVES_SUB = 452
local GLIDER_SUBS = { [413] = true, [414] = true, [415] = true }

F.CUST_SLOT = {
    NONE = 0,
    HeadEquipemtSlot = 1,
    HairEquipemtSlot = 2,
    HatEquipemtSlot = 3,
    FaceEquipemtSlot = 4,
    ClothesEquipemtSlot = 5,
    PantsEquipemtSlot = 6,
    ShoesEquipemtSlot = 7,
    BackpackEquipemtSlot = 8,
    HelmetEquipemtSlot = 9,
    ArmorEquipemtSlot = 10,
    ParachuteEquipemtSlot = 11,
    GlassEquipemtSlot = 12,
    NightVisionEquipemtSlot = 13,
    BeardEquipemtSlot = 14,
    GlideEquipemtSlot = 15,
    HandEffectEquipemtSlot = 16,
    BackPack_PendantSlot = 17,
}
_G.CustSlotType = F.CUST_SLOT

local CHASSIS_LIGHT_SUB = 7302
local CHASSIS_LIGHT_IDS = { [7302001] = true, [7302002] = true }
local DEFAULT_CHASSIS_LIGHT = 7302002
local PARACHUTE_SUB = 701   
local DEFAULT_PARACHUTE_RES = 703001  
local TAB_SUIT = 10
local TAB_CLOTHES = 3
local PAGE_AVATAR = 1
local PAGE_VEHICLE = 6
local PAGE_PARACHUTE = 5
local HALL_THEME_TYPE = 202
local SUBTYPE_DEFAULT_TAB = {
    [401] = 1, [402] = 2, [403] = 10, [404] = 4, [405] = 5, [407] = 14,
    [501] = 15, [504] = 15, [502] = 16, [505] = 16,
}
local HAT_SUBS = { [401] = true }
local HELMET_SUBS = { [502] = true, [505] = true }
local HEAD_SUBS = { [401] = true } 
local BAG_SUBS = { [501] = true, [504] = true }
local FACE_SUBS = { [402] = true, [407] = true }
local BODY_SUBS = { [404] = true, [405] = true, [501] = true, [504] = true, [502] = true, [505] = true }
local GUN_SUB = { [101]=true, [102]=true, [103]=true, [104]=true, [105]=true, [106]=true, [107]=true }
local NET_OK = NetErrorCode_NONE or "ok"

local R = { insToRes = {}, resToIns = {}, byWeapon = {} }
local _matchApplied = false

_G.AddOutfitPersist = _G.AddOutfitPersist or { path = nil, dirty = false, scheduled = false, loaded = nil, lastWritten = nil, configVehicleSlots = nil, configWeapons = nil, configSlots = nil, lobbyVehicleSubType = nil, lobbyVehicleIns = nil, lobbyVehicleResID = nil, hallThemeResID = nil, hallThemeIns = nil, configChassisLight = nil, configChassisLightMap = nil }
local PERSIST = _G.AddOutfitPersist

F.persistMarkDirty = function() end

local PERF = {
    lobbySynced     = false,
    mappingsDirty   = true,
    desiredSkins    = nil,
    skinTarget      = {},
    matchActive     = false,
    lastBootstrapAt = 0,
    wearDoneThisMatch = false,  
}
local MATCH_TICK_SEC    = 3.0
local MATCH_MAX_SEC     = 45.0
local BOOTSTRAP_COOLDOWN = 2.0
local INJECT_RETRY_MAX  = 5
local INJECT_RETRY_SEC  = 3.0

function F.lobbyState()
    _G.AddOutfitLobbyState = _G.AddOutfitLobbyState or {
        wardrobeRefreshed = false,
        reapplyScheduled  = false,
        reapplyDone       = false,
        outfitResolved    = false,
        skinResolved      = false,
        cachedOutfit      = nil,
        cachedSkin        = nil,
        injectRefreshGen  = 0,
        lobbySynced       = false,
    }
    return _G.AddOutfitLobbyState
end

local LOBBY = setmetatable({}, {
    __index = function(_, k) return F.lobbyState()[k] end,
    __newindex = function(_, k, v) F.lobbyState()[k] = v end,
})

function F.invalidateLobbyResolved()
    LOBBY.outfitResolved = false
    LOBBY.skinResolved   = false
    LOBBY.cachedOutfit   = nil
    LOBBY.cachedSkin     = nil
end

function F.perfInvalidateLobby()
    LOBBY.lobbySynced   = false
    PERF.mappingsDirty = true
    PERF.desiredSkins  = nil
    for k in pairs(PERF.skinTarget) do PERF.skinTarget[k] = nil end
    F.invalidateLobbyResolved()
end

function F.cache()
    _G.AddOutfitEquippedCache = _G.AddOutfitEquippedCache or {
        outfitRes = nil, outfitIns = nil,
        hatRes = nil, hatIns = nil,
        maskRes = nil, maskIns = nil,
        glassRes = nil, glassIns = nil,
        tshirtRes = nil, tshirtIns = nil,
        pantsRes = nil, pantsIns = nil,
        shoesRes = nil, shoesIns = nil,
        bagRes = nil, bagIns = nil,
        helmetRes = nil, helmetIns = nil,
        weapons = {},
        vehicleSlots = {},  
        hallThemeRes = nil, hallThemeIns = nil,
        parachuteRes = nil, parachuteIns = nil,
        gliderRes = nil, gliderIns = nil,
        glovesRes = nil, glovesIns = nil,
    }
    return _G.AddOutfitEquippedCache
end

function F.cfg(resID)
    if not resID or not CDataTable or not CDataTable.GetTableData then return nil end
    return CDataTable.GetTableData("Item", resID)
end

function F.subType(c)
    return c and (c.ItemSubType or c.itemSubType) or nil
end

function F.wardrobeTab(resID)
    local c = F.cfg(resID)
    return c and tonumber(c.WardrobeTab) or 0
end

function F.depotResID(v)
    return v and tonumber(v.resID or v.res_id) or nil
end

function F.resToCustSlot(resID, st)
    resID, st = tonumber(resID), tonumber(st)
    if not resID or resID <= 0 then return nil end
    st = st or F.subType(F.cfg(resID))
    if st == HAT_SUB or HAT_SUBS[st] then return F.CUST_SLOT.HatEquipemtSlot end
    if st == OUTFIT_SUB then return F.CUST_SLOT.ClothesEquipemtSlot end
    if st == PANTS_SUB then return F.CUST_SLOT.PantsEquipemtSlot end
    if st == SHOES_SUB then return F.CUST_SLOT.ShoesEquipemtSlot end
    if st == MASK_SUB then return F.CUST_SLOT.FaceEquipemtSlot end
    if st == GLASS_SUB then return F.CUST_SLOT.GlassEquipemtSlot end
    if st == GLOVES_SUB then return F.CUST_SLOT.HandEffectEquipemtSlot end
    if BAG_SUBS[st] then return F.CUST_SLOT.BackpackEquipemtSlot end
    if HELMET_SUBS[st] then return F.CUST_SLOT.HelmetEquipemtSlot end
    if F.isParachuteRes(resID) or st == PARACHUTE_SUB then return F.CUST_SLOT.ParachuteEquipemtSlot end
    if F.isGlideRes(resID) or GLIDER_SUBS[st] then return F.CUST_SLOT.GlideEquipemtSlot end
    return nil
end

function F.isSuitRes(resID)
    if F.subType(F.cfg(resID)) ~= OUTFIT_SUB then return false end
    return F.wardrobeTab(resID) ~= TAB_CLOTHES
end

function F.isTshirtRes(resID)
    return F.subType(F.cfg(resID)) == OUTFIT_SUB and F.wardrobeTab(resID) == TAB_CLOTHES
end

function F.weaponIdFromSkin(resID)
    local m = CDataTable and CDataTable.GetTableData and CDataTable.GetTableData("WeaponSkinMapping", resID)
    if not m then return nil end
    return m.WeaponID or m.WeaponId
end

function F.isValidWeaponId(weaponID)
    weaponID = tonumber(weaponID)
    if not weaponID or weaponID <= 0 then return false end
    if weaponID == MELEE_ID then return true end
    return weaponID >= 101000 and weaponID < 108000
end

function F.isValidWeaponPersistEntry(weaponID, resID)
    weaponID, resID = tonumber(weaponID), tonumber(resID)
    if not F.isValidWeaponId(weaponID) or not resID or resID <= 0 then return false end
    if weaponID == resID then return false end
    if resID >= 1800000 and resID < 1810000 then return false end
    if resID >= 1900000 and resID < 2000000 then return false end
    if F.isInjectedRes(resID) then
        local wid = tonumber(F.weaponIdFromSkin(resID))
        return wid and wid == weaponID
    end
    local wid = tonumber(F.weaponIdFromSkin(resID))
    return wid and wid == weaponID
end

function F.sanitizeConfigWeapons(wmap)
    if type(wmap) ~= "table" then return {} end
    local clean = {}
    for wid, res in pairs(wmap) do
        wid, res = tonumber(wid), tonumber(res)
        if F.isValidWeaponPersistEntry(wid, res) then clean[wid] = res end
    end
    return clean
end

function F.indexWeaponSkin(resID, insID)
    resID, insID = tonumber(resID), tonumber(insID)
    if not resID or not insID then return end
    local c = F.cfg(resID)
    local st = F.subType(c)
    if not (GUN_SUB[st] or st == MELEE_ID) then return end
    local wid = F.weaponIdFromSkin(resID)
    wid = tonumber(wid)
    if not wid or wid <= 0 then return end
    R.byWeapon[wid] = R.byWeapon[wid] or {}
    R.byWeapon[wid][resID] = insID
end

function F.isInjectedIns(ins)
    return ins and R.insToRes[tonumber(ins)] ~= nil
end

function F.isInjectedRes(res)
    return res and R.resToIns[tonumber(res)] ~= nil
end

function F.isWeaponSkinRes(resID)
    resID = tonumber(resID)
    if not resID then return false end
    local st = F.subType(F.cfg(resID))
    return GUN_SUB[st] or st == MELEE_ID
end

function F.isWeaponSkinIns(insID)
    insID = tonumber(insID)
    if not insID then return false end
    local res = R.insToRes[insID]
    return res and F.isWeaponSkinRes(res)
end

function F.cleanArmoryPollution()
    pcall(function()
        local Arm = require("client.logic.armory.logic_armory")
        if not Arm.rsp_list then return end
        if Arm.rsp_list.install_list then
            for wid, entry in pairs(Arm.rsp_list.install_list) do
                local ins = tonumber(entry and entry.skin_id)
                if ins and not F.isWeaponSkinIns(ins) then
                    Arm.rsp_list.install_list[wid] = nil
                end
            end
        end
        if Arm.rsp_list.skin_list then
            for wid, skins in pairs(Arm.rsp_list.skin_list) do
                if type(skins) == "table" then
                    for resID in pairs(skins) do
                        if not F.isWeaponSkinRes(tonumber(resID)) then
                            skins[resID] = nil
                        end
                    end
                end
            end
        end
    end)
end

function F.depotSubType(insID, resID)
    resID = tonumber(resID) or tonumber(R.insToRes[insID])
    local st = F.subType(F.cfg(resID))
    if st then return st end
    local wd = require("client.slua.logic.wardrobe.wardrobe_data")
    local d = wd:GetHallDepotItemDataByInsID(insID)
    return d and tonumber(d.itemSubType)
end

function F.tryLocalWearByIns(insID)
    insID = tonumber(insID)
    if not insID then return false end
    if _G.LexusConfig and _G.LexusConfig.ModSkin == false then return false end 
    local resID = R.insToRes[insID]
    local wd = require("client.slua.logic.wardrobe.wardrobe_data")
    local d = wd:GetHallDepotItemDataByInsID(insID)
    if not resID and d then resID = tonumber(d.resID or d.res_id) end
    if not resID or resID <= 0 then return false end
    local st = F.depotSubType(insID, resID)

    local function mapLocal()
        if not R.insToRes[insID] then
            R.insToRes[insID] = resID
            R.resToIns[resID] = insID
        end
    end

    if st == GLOVES_SUB then mapLocal(); F.putOnGloves(insID) return true end
    F.clearItemExpire(d, insID, resID)
    F.ensureDepotItemValid(insID, resID)
    if F.isParachuteRes(resID) then mapLocal(); return F.putOnParachute(insID) end
    if F.isGlideRes(resID) or GLIDER_SUBS[st] then mapLocal(); return F.putOnGlider(insID) end

    if st == OUTFIT_SUB then
        mapLocal()
        if F.isSuitRes(resID) or F.wardrobeTab(resID) == TAB_SUIT then
            F.putOnOutfit(insID)
        else
            F.putOnRoleWear(insID)
        end
        return true
    end
    if st == HAT_SUB or HEAD_SUBS[st] then mapLocal(); F.putOnHat(insID) return true end
    if FACE_SUBS[st] then mapLocal(); F.putOnFaceAccessory(insID) return true end
    if BODY_SUBS[st] or HELMET_SUBS[st] then mapLocal(); F.putOnRoleWear(insID) return true end

    if not F.isInjectedIns(insID) then return false end
    if GUN_SUB[st] then
        local wid = F.weaponIdFromSkin(resID)
        if wid then F.equipWeaponSkin(wid, insID) end
        return true
    end
    if st == MELEE_ID then F.equipWeaponSkin(MELEE_ID, insID) return true end
    if F.isHallThemeRes(resID) and (F.isInjectedIns(insID) or F.isInjectedRes(resID)) then
        mapLocal()
        return F.putOnHallTheme(insID)
    end
    if F.isVehicleRes(resID) and (F.isInjectedIns(insID) or F.isInjectedRes(resID)) then
        mapLocal()
        return F.putOnVehicle(insID)
    end
    return false
end

function F.isHallThemeRes(resID)
    local c = F.cfg(tonumber(resID))
    if not c then return false end
    local t = c.ItemType or c.itemType
    return t == HALL_THEME_TYPE
end

function F.isResourcesReady(resID)
    resID = tonumber(resID)
    if not resID or resID <= 0 then return false end
    if not F.isInjectedRes(resID) then return true end
    local ready = false
    pcall(function()
        local PufferConst = require("client.slua.logic.download.puffer_const")
        local mgr = ModuleManager.GetModule(ModuleManager.CommonModuleConfig.puffer_odpak_manager)
        if mgr and mgr.GetStateByItemID then
            local st = mgr:GetStateByItemID(resID)
            ready = st == PufferConst.ENUM_DownloadState.Done
        end
    end)
    return ready
end

function F.requestResourceDownload(resID)
    resID = tonumber(resID)
    if not resID or resID <= 0 or not F.isInjectedRes(resID) then return end
    if F.isResourcesReady(resID) then return end
    _G.AddOutfitDownloadQueued = _G.AddOutfitDownloadQueued or {}
    if _G.AddOutfitDownloadQueued[resID] then return end
    _G.AddOutfitDownloadQueued[resID] = true
    pcall(function()
        local PM = require("client.slua.logic.download.puffer.puffer_manager")
        local PufferConst = require("client.slua.logic.download.puffer_const")
        PM.Download(PufferConst.ENUM_DownloadType.ODPAK, { resID }, "AddOutfit", function()
            _G.AddOutfitDownloadQueued[resID] = nil
        end)
    end)
end

function F.ensureInjectedResources()
    for res in pairs(R.resToIns) do
        F.requestResourceDownload(tonumber(res))
    end
end

function F.restorePufferHooks()
    pcall(function()
        local mgr = ModuleManager.GetModule(ModuleManager.CommonModuleConfig.puffer_odpak_manager)
        if mgr and _G.AddOutfitPufferOrig then
            mgr.GetStateByItemID = _G.AddOutfitPufferOrig
        end
    end)
    pcall(function()
        local PM = require("client.slua.logic.download.puffer.puffer_manager")
        if PM and _G.AddOutfitPufferGetStateOrig then
            PM.GetState = _G.AddOutfitPufferGetStateOrig
        end
    end)
    pcall(function()
        local VAC = require("GameLua.GameCore.Module.Vehicle.Component.VehicleAvatarComponent")
        local vacImpl = VAC and VAC.__inner_impl
        if vacImpl and _G.AddOutfitVehOrigAssets then
            vacImpl.LuaIsAssetsAlreadyAvailable = _G.AddOutfitVehOrigAssets
        end
    end)
end

function F.invalidateSocialWearCache()
    local s = _G.AddOutfitSocialState
    if s then
        s.wearPatchKey, s.snapshotKey, s.fullSnapshot, s.lastHandSkin = nil, nil, nil, nil
    end
end

function F.clearWeaponEquippedMark(weaponID)
    _G.AddOutfitWeaponEquipped = _G.AddOutfitWeaponEquipped or {}
    if weaponID then
        _G.AddOutfitWeaponEquipped[tonumber(weaponID)] = nil
    else
        for k in pairs(_G.AddOutfitWeaponEquipped) do _G.AddOutfitWeaponEquipped[k] = nil end
    end
end

function F.isWeaponVisuallyEquipped(weaponID, insID)
    weaponID, insID = tonumber(weaponID), tonumber(insID)
    if not weaponID or not insID then return false end
    return _G.AddOutfitWeaponEquipped and _G.AddOutfitWeaponEquipped[weaponID] == insID
end

function F.saveWeaponToCache(weaponID, resID, insID)
    F.clearWeaponEquippedMark(weaponID)
    weaponID, resID, insID = tonumber(weaponID), tonumber(resID), tonumber(insID)
    if not F.isValidWeaponPersistEntry(weaponID, resID) then return end
    local cch = F.cache()
    cch.weapons[weaponID] = { resID = resID, insID = insID or 0 }
    PERSIST.configWeapons = PERSIST.configWeapons or {}
    PERSIST.configWeapons[weaponID] = resID
    _G.AddOutfitLastAppliedSkin = {}
    _matchApplied = false
    F.perfInvalidateLobby()
    F.invalidateSocialWearCache()
    F.persistMarkDirty()
    F.log("ذاكرة سكن", weaponID, "→", resID)
end

function F.cacheWeaponSkinFromIns(weaponID, insID)
    weaponID, insID = tonumber(weaponID), tonumber(insID)
    if not weaponID or not insID or insID <= 0 then return end
    if F.isInjectedIns(insID) then
        F.saveWeaponToCache(weaponID, R.insToRes[insID], insID)
        return
    end
    pcall(function()
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local d = wd:GetValidHallDepotItemDataByInsID(insID) or wd:GetHallDepotItemDataByInsID(insID)
        if d and d.resID and tonumber(d.resID) > 0 then
            F.saveWeaponToCache(weaponID, tonumber(d.resID), insID)
        end
    end)
end

function F.saveEquip(resID, insID)
    resID, insID = tonumber(resID), tonumber(insID)
    if not resID or not insID then return end
    local c = F.cfg(resID)
    local st = F.subType(c)
    local cch = F.cache()
    if st == OUTFIT_SUB then
        if F.wardrobeTab(resID) == TAB_CLOTHES then
            cch.tshirtRes, cch.tshirtIns = resID, insID
            _G.AddOutfitLastLobbyTshirtRes = resID
            F.persistRememberSlot("tshirt", resID)
        else
            cch.outfitRes, cch.outfitIns = resID, insID
            _G.AddOutfitLastLobbyOutfitRes = resID
            F.persistRememberSlot("outfit", resID)
            F.invalidateSocialWearCache()
        end
    elseif st == HAT_SUB then
        cch.hatRes, cch.hatIns = resID, insID
        _G.AddOutfitLastLobbyHatRes = resID
        F.persistRememberSlot("hat", resID)
    elseif st == MASK_SUB then
        cch.maskRes, cch.maskIns = resID, insID
        _G.AddOutfitLastLobbyMaskRes = resID
        F.persistRememberSlot("mask", resID)
    elseif st == GLASS_SUB then
        cch.glassRes, cch.glassIns = resID, insID
        _G.AddOutfitLastLobbyGlassRes = resID
        F.persistRememberSlot("glass", resID)
    elseif st == PANTS_SUB then
        cch.pantsRes, cch.pantsIns = resID, insID
        _G.AddOutfitLastLobbyPantsRes = resID
        F.persistRememberSlot("pants", resID)
    elseif st == SHOES_SUB then
        cch.shoesRes, cch.shoesIns = resID, insID
        _G.AddOutfitLastLobbyShoesRes = resID
        F.persistRememberSlot("shoes", resID)
    elseif BAG_SUBS[st] then
        cch.bagRes, cch.bagIns = resID, insID
        _G.AddOutfitLastLobbyBagRes = resID
        F.persistRememberSlot("bag", resID)
    elseif HELMET_SUBS[st] then
        cch.helmetRes, cch.helmetIns = resID, insID
        _G.AddOutfitLastLobbyHelmetRes = resID
        F.persistRememberSlot("helmet", resID)
    elseif st == PARACHUTE_SUB then
        cch.parachuteRes, cch.parachuteIns = resID, insID
        _G.AddOutfitLastLobbyParachuteRes = resID
        F.persistRememberSlot("parachute", resID)
    elseif F.isGlideRes(resID) then
        cch.gliderRes, cch.gliderIns = resID, insID
        _G.AddOutfitLastLobbyGliderRes = resID
        F.persistRememberSlot("glider", resID)
    elseif st == GLOVES_SUB then
        cch.glovesRes, cch.glovesIns = resID, insID
        _G.AddOutfitLastLobbyGlovesRes = resID
        F.persistRememberSlot("gloves", resID)
    elseif GUN_SUB[st] then
        local wid = F.weaponIdFromSkin(resID)
        if wid then F.saveWeaponToCache(wid, resID, insID) end
    elseif st == MELEE_ID then
        F.saveWeaponToCache(MELEE_ID, resID, insID)
    end
    _matchApplied = false
    F.perfInvalidateLobby()
    F.persistMarkDirty()
end

function F.findWornInsBySubType(st, filterFn)
    st = tonumber(st)
    if not st then return nil end
    local wd = require("client.slua.logic.wardrobe.wardrobe_data")
    local AvatarData = require("client.logic.data.AvatarData")
    for _, ins in pairs(AvatarData.GetRoleWear()) do
        ins = tonumber(ins)
        if ins and ins > 0 then
            local d = wd:GetHallDepotItemDataByInsID(ins)
            if d and tonumber(d.itemSubType) == st then
                local res = tonumber(d.resID)
                if not filterFn or filterFn(res, d) then
                    return ins, res
                end
            end
        end
    end
    return nil
end

function F.syncHatCacheFromLobby()
    local cch = F.cache()
    pcall(function()
        local ins, res = F.findWornInsBySubType(HAT_SUB)
        if ins and res and tonumber(res) > 0 then
            cch.hatRes, cch.hatIns = tonumber(res), ins
            return
        end
        local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
        local bag = fbd.GetCurrentFashionBag and fbd:GetCurrentFashionBag()
        local headIns = tonumber(bag and bag.head_show) or 0
        if headIns <= 0 then return end
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local d = wd:GetValidHallDepotItemDataByInsID(headIns) or wd:GetHallDepotItemDataByInsID(headIns)
        if not d or not d.resID or tonumber(d.resID) <= 0 then return end
        local st = tonumber(d.itemSubType or F.subType(F.cfg(d.resID)))
        if HEAD_SUBS[st] then
            cch.hatRes, cch.hatIns = tonumber(d.resID), headIns
        end
    end)
end

function F.syncFaceCacheFromLobby()
    local cch = F.cache()
    pcall(function()
        local ins, res = F.findWornInsBySubType(MASK_SUB)
        if ins and res and tonumber(res) > 0 then
            cch.maskRes, cch.maskIns = tonumber(res), ins
            _G.AddOutfitLastLobbyMaskRes = tonumber(res)
        end
    end)
    pcall(function()
        local ins, res = F.findWornInsBySubType(GLASS_SUB)
        if ins and res and tonumber(res) > 0 then
            cch.glassRes, cch.glassIns = tonumber(res), ins
            _G.AddOutfitLastLobbyGlassRes = tonumber(res)
        end
    end)
end

function F.syncBodyCacheFromLobby()
    local cch = F.cache()
    pcall(function()
        local ins, res = F.findWornInsBySubType(OUTFIT_SUB, function(r) return F.wardrobeTab(r) == TAB_CLOTHES end)
        if ins and res and tonumber(res) > 0 then
            cch.tshirtRes, cch.tshirtIns = tonumber(res), ins
            _G.AddOutfitLastLobbyTshirtRes = tonumber(res)
        end
    end)
    pcall(function()
        local ins, res = F.findWornInsBySubType(PANTS_SUB)
        if ins and res and tonumber(res) > 0 then
            cch.pantsRes, cch.pantsIns = tonumber(res), ins
            _G.AddOutfitLastLobbyPantsRes = tonumber(res)
        end
    end)
    pcall(function()
        local ins, res = F.findWornInsBySubType(SHOES_SUB)
        if ins and res and tonumber(res) > 0 then
            cch.shoesRes, cch.shoesIns = tonumber(res), ins
            _G.AddOutfitLastLobbyShoesRes = tonumber(res)
        end
    end)
    pcall(function()
        local ins, res = F.findWornInsBySubType(GLOVES_SUB)
        if ins and res and tonumber(res) > 0 then
            cch.glovesRes, cch.glovesIns = tonumber(res), ins
            _G.AddOutfitLastLobbyGlovesRes = tonumber(res)
        end
    end)
    pcall(function()
        for st in pairs(BAG_SUBS) do
            local ins, res = F.findWornInsBySubType(st)
            if ins and res and tonumber(res) > 0 then
                cch.bagRes, cch.bagIns = tonumber(res), ins
                _G.AddOutfitLastLobbyBagRes = tonumber(res)
                break
            end
        end
    end)
    pcall(function()
        for st in pairs(HELMET_SUBS) do
            local ins, res = F.findWornInsBySubType(st)
            if ins and res and tonumber(res) > 0 then
                cch.helmetRes, cch.helmetIns = tonumber(res), ins
                _G.AddOutfitLastLobbyHelmetRes = tonumber(res)
                break
            end
        end
    end)
    pcall(function()
        local ins, res = F.findWornInsBySubType(OUTFIT_SUB, function(r) return F.isSuitRes(r) end)
        if ins and res and tonumber(res) > 0 then
            cch.outfitRes, cch.outfitIns = tonumber(res), ins
            _G.AddOutfitLastLobbyOutfitRes = tonumber(res)
        end
    end)
end

function F.syncAirborneCacheFromLobby(saveToConfig)
    local cch = F.cache()
    local cfgPara = tonumber(PERSIST.configSlots and PERSIST.configSlots.parachute)
    local cfgGlide = tonumber(PERSIST.configSlots and PERSIST.configSlots.glider)
    local changed = false

    local function maybeSave(slotName, res)
        if not saveToConfig or not res or res <= 0 then return end
        if slotName == "parachute" and res == DEFAULT_PARACHUTE_RES
            and cfgPara and cfgPara > 0 and cfgPara ~= DEFAULT_PARACHUTE_RES then
            return
        end
        F.persistRememberSlot(slotName, res)
        changed = true
    end

    local function applyPara(res, ins)
        res, ins = tonumber(res), tonumber(ins)
        if not res or not ins or not F.isParachuteRes(res) then return end
        if cfgPara and cfgPara > 0 and not saveToConfig then
            if res == cfgPara then cch.parachuteIns = ins end
            return
        end
        if res == DEFAULT_PARACHUTE_RES and not saveToConfig then return end
        if cch.parachuteRes ~= res or cch.parachuteIns ~= ins then
            cch.parachuteRes, cch.parachuteIns = res, ins
            _G.AddOutfitLastLobbyParachuteRes = res
            maybeSave("parachute", res)
        end
    end

    local function applyGlide(res, ins)
        res, ins = tonumber(res), tonumber(ins)
        if not res or not ins or not F.isGlideRes(res) then return end
        if cfgGlide and cfgGlide > 0 and not saveToConfig then
            if res == cfgGlide then cch.gliderIns = ins end
            return
        end
        if cch.gliderRes ~= res or cch.gliderIns ~= ins then
            cch.gliderRes, cch.gliderIns = res, ins
            _G.AddOutfitLastLobbyGliderRes = res
            maybeSave("glider", res)
        end
    end

    pcall(function()
        local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local paraIns = tonumber(fbd.GetParachute and fbd:GetParachute()) or 0
        if paraIns > 0 then
            local d = wd:GetValidHallDepotItemDataByInsID(paraIns) or wd:GetHallDepotItemDataByInsID(paraIns)
            applyPara(d and tonumber(d.resID), paraIns)
        end
        local glideIns = tonumber(fbd.GetAircraftOrGliding and fbd:GetAircraftOrGliding()) or 0
        if glideIns > 0 then
            local d = wd:GetValidHallDepotItemDataByInsID(glideIns) or wd:GetHallDepotItemDataByInsID(glideIns)
            applyGlide(d and tonumber(d.resID), glideIns)
        end
    end)
    pcall(function()
        for st in pairs(GLIDER_SUBS) do
            local ins, res = F.findWornInsBySubType(st)
            if ins and res then applyGlide(res, ins) break end
        end
        local ins, res = F.findWornInsBySubType(PARACHUTE_SUB)
        if ins and res then applyPara(res, ins) end
    end)
    if changed then F.persistMarkDirty() end
end

function F.syncWeaponCacheFromLobby(force)
    if LOBBY.lobbySynced and not force then return end
    LOBBY.lobbySynced = true
    PERF.mappingsDirty = true
    PERF.desiredSkins = nil
    for k in pairs(PERF.skinTarget) do PERF.skinTarget[k] = nil end
    local cch = F.cache()
    pcall(function()
        local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
        local bag = fbd.GetCurrentFashionBag and fbd:GetCurrentFashionBag()
        if bag and bag.weapon_skin_list then
            for weaponID, entry in pairs(bag.weapon_skin_list) do
                weaponID = tonumber(weaponID)
                local insID = tonumber(entry and (entry.skin_id or entry.skinId)) or 0
                if weaponID and weaponID > 0 and insID > 0 then
                    local res
                    if F.isInjectedIns(insID) then
                        res = tonumber(R.insToRes[insID])
                    else
                        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
                        local d = wd:GetValidHallDepotItemDataByInsID(insID)
                            or wd:GetHallDepotItemDataByInsID(insID)
                        res = d and tonumber(d.resID)
                    end
                    if res and res > 0 and F.isValidWeaponPersistEntry(weaponID, res) then
                        cch.weapons[weaponID] = { resID = res, insID = insID }
                    end
                end
            end
        end
    end)
    pcall(function()
        local Arm = require("client.logic.armory.logic_armory")
        if Arm.rsp_list and Arm.rsp_list.install_list then
            for weaponID, entry in pairs(Arm.rsp_list.install_list) do
                weaponID = tonumber(weaponID)
                local insID = tonumber(entry and entry.skin_id) or 0
                if weaponID and weaponID > 0 and insID > 0 then
                    local res
                    if F.isInjectedIns(insID) then
                        res = tonumber(R.insToRes[insID])
                    else
                        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
                        local d = wd:GetValidHallDepotItemDataByInsID(insID)
                            or wd:GetHallDepotItemDataByInsID(insID)
                        res = d and tonumber(d.resID)
                    end
                    if res and res > 0 and F.isValidWeaponPersistEntry(weaponID, res) then
                        cch.weapons[weaponID] = { resID = res, insID = insID }
                    end
                end
            end
        end
    end)
    F.syncHatCacheFromLobby()
    F.syncFaceCacheFromLobby()
    F.syncBodyCacheFromLobby()
end

function F.getCachedWeaponSkin(weaponID)
    weaponID = tonumber(weaponID) or 0
    if weaponID <= 0 then return nil end
    F.syncWeaponCacheFromLobby()
    local w = F.cache().weapons[weaponID]
    if w and w.resID and w.resID > 0 then return w.resID end
    return nil
end

function F.getMatchWeaponSkin(weaponID)
    weaponID = tonumber(weaponID) or 0
    local fromCache = F.getCachedWeaponSkin(weaponID)
    if fromCache then return fromCache end
    if MATCH_CONFIG.weaponSkins then
        local fixed = tonumber(MATCH_CONFIG.weaponSkins[weaponID])
        if fixed and fixed > 0 then return fixed end
    end
    return nil
end

function F.removeRoleWearBySubType(st, filterFn)
    st = tonumber(st)
    if not st then return end
    local wd = require("client.slua.logic.wardrobe.wardrobe_data")
    local AvatarData = require("client.logic.data.AvatarData")
    for _, ins in pairs(AvatarData.GetRoleWear()) do
        ins = tonumber(ins)
        if ins and ins > 0 then
            local d = wd:GetHallDepotItemDataByInsID(ins)
            if d and tonumber(d.itemSubType) == st then
                local res = tonumber(d.resID)
                if not filterFn or filterFn(res, d) then
                    AvatarData.RemoveRoleWearDataByValue(ins)
                end
            end
        end
    end
end

function F.syncFashionBagRolewear()
    pcall(function()
        local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
        fbd:SaveRolewearToFashionBag(fbd:GetFashionBagUseIndex())
    end)
end

local _ticker
pcall(function() _ticker = require("common.time_ticker") end)
function F.later(sec, fn)
    if _G.SetTimer then pcall(_G.SetTimer, sec, fn) return end
    if _ticker and _ticker.AddTimer then pcall(_ticker.AddTimer, sec, fn) end
end

function F.getPC()
    if slua_GameFrontendHUD then
        local pc = slua_GameFrontendHUD:GetPlayerController()
        if slua.isValid(pc) then return pc end
    end
    local ok, gd = pcall(require, "GameLua.GameCore.Data.GameplayData")
    if ok and gd then
        local pc = gd.GetPlayerController()
        if slua.isValid(pc) then return pc end
    end
    return nil
end

function F.syncVehicleSlotsToDataMgr()
    local cch = F.cache()
    DataMgr.VehicleSlotList = DataMgr.VehicleSlotList or {}
    for subType, slots in pairs(cch.vehicleSlots or {}) do
        local arr = DataMgr.VehicleSlotList[subType]
        if not arr then arr = {}; DataMgr.VehicleSlotList[subType] = arr end
        for k in pairs(arr) do arr[k] = nil end
        for idx, e in pairs(slots or {}) do
            if e and tonumber(e.insID) and tonumber(e.insID) > 0 then
                arr[tonumber(idx)] = tonumber(e.insID)
            end
        end
    end
end

function F.mergeInjectedIntoVehicleSlotList(serverList)
    serverList = serverList or {}
    local cch = F.cache()
    for subType, slots in pairs(cch.vehicleSlots or {}) do
        subType = tonumber(subType)
        if subType and type(slots) == "table" then
            local arr = serverList[subType]
            if not arr then arr = {}; serverList[subType] = arr end
            for idx, e in pairs(slots) do
                idx = tonumber(idx)
                local insID = e and tonumber(e.insID)
                if idx and insID and insID > 0 and F.isInjectedIns(insID) then
                    arr[idx] = insID
                end
            end
        end
    end
    local cfg = PERSIST.configVehicleSlots
    if cfg then
        for subType, slotMap in pairs(cfg) do
            subType = tonumber(subType)
            if subType and type(slotMap) == "table" then
                local arr = serverList[subType]
                if not arr then arr = {}; serverList[subType] = arr end
                for idx, res in pairs(slotMap) do
                    idx, res = tonumber(idx), tonumber(res)
                    local ins = res and R.resToIns[res]
                    if idx and ins and F.isInjectedIns(ins) then
                        arr[idx] = ins
                    end
                end
            end
        end
    end
    return serverList
end

function F.applyVehicleSlotsFromConfigMap(slotMap)
    if not slotMap or not next(slotMap) then return false end
    local cch = F.cache()
    cch.vehicleSlots = cch.vehicleSlots or {}
    local any = false
    for subType, slots in pairs(slotMap) do
        subType = tonumber(subType)
        if subType then
            cch.vehicleSlots[subType] = cch.vehicleSlots[subType] or {}
            for idx, res in pairs(slots) do
                idx, res = tonumber(idx), tonumber(res)
                local ins = res and R.resToIns[res]
                if idx and ins then
                    cch.vehicleSlots[subType][idx] = { resID = res, insID = ins }
                    any = true
                end
            end
        end
    end
    return any
end

function F.notifyVehicleSlotUI()
    pcall(function()
        local WRH = require("client.network.Protocol.WardrobeNewHandler")
        WRH.on_depot_modify_combat_vehicle_rsp(0, DataMgr.VehicleSlotList or {})
    end)
end

function F.mergeInjectedVehicleSkinTable(serverTable)
    serverTable = serverTable or {}
    local cfg = PERSIST.configVehicleSlots
    if not cfg then return serverTable end
    for subType, slotMap in pairs(cfg) do
        subType = tonumber(subType)
        if subType and type(slotMap) == "table" then
            local res = tonumber(slotMap[1] or slotMap["1"])
            local ins = res and R.resToIns[res]
            if ins and F.isInjectedIns(ins) then
                serverTable[subType] = ins
            end
        end
    end
    local cch = F.cache()
    for subType, slots in pairs(cch.vehicleSlots or {}) do
        subType = tonumber(subType)
        local e = slots and (slots[1] or slots["1"])
        local insID = e and tonumber(e.insID)
        if subType and insID and insID > 0 and F.isInjectedIns(insID) then
            serverTable[subType] = insID
        end
    end
    return serverTable
end

function F.equipVehicleTypesFromConfig(slotMap)
    slotMap = slotMap or PERSIST.configVehicleSlots
    if not slotMap or not next(slotMap) then return false end
    DataMgr.vehicleSkinInsIDTable = DataMgr.vehicleSkinInsIDTable or {}
    local subTypes = {}
    for st in pairs(slotMap) do
        local n = tonumber(st)
        if n then subTypes[#subTypes + 1] = n end
    end
    table.sort(subTypes)
    local any, lobbyRes, lobbyIns = false, nil, nil
    for _, subType in ipairs(subTypes) do
        local slots = slotMap[subType] or slotMap[tostring(subType)]
        if type(slots) == "table" then
            local res = tonumber(slots[1] or slots["1"])
            local ins = res and R.resToIns[res]
            if ins and F.isInjectedIns(ins) then
                DataMgr.vehicleSkinInsIDTable[subType] = ins
                any = true
                if not lobbyIns then
                    lobbyRes, lobbyIns = res, ins
                end
            end
        end
    end
    if any then
        pcall(function()
            local TabSurveillance = require("client.slua.logic.wardrobe.tab_surveillance")
            TabSurveillance.VehicleChange()
        end)
    end
    return any, lobbyRes, lobbyIns
end

function F.applyLobbyVehicleDisplay(resID, insID, showVehicle)
    insID = tonumber(insID)
    resID = tonumber(resID)
    if not insID or insID <= 0 then return end
    _G.AddOutfitApplyingConfig = true
    pcall(function() DataMgr.vst_skin = insID end)
    pcall(function()
        local HallThemeUtils = require("client.logic.lobby.hall_theme_utils")
        HallThemeUtils.ProcPutOnVehicle({ res_id = resID, instid = insID }, showVehicle ~= false)
    end)
    pcall(F.applyVehicleSkinsToPC)
    _G.AddOutfitApplyingConfig = false
end

function F.setLobbyVehicleManual(subType, resID, insID)
    insID = tonumber(insID)
    resID = tonumber(resID)
    subType = tonumber(subType)
    if not insID then return end
    if F.isChassisLightId(resID) or subType == CHASSIS_LIGHT_SUB then return end
    if resID and not F.isVehicleRes(resID) then return end
    if not F.isInjectedIns(insID) and not F.isVehicleRes(resID) then return end
    if not resID then resID = R.insToRes[insID] end
    if not subType and resID then subType = tonumber(F.vehicleSubType(resID)) end
    _G.AddOutfitLobbyVeh = _G.AddOutfitLobbyVeh or {}
    _G.AddOutfitLobbyVeh.manual = true
    _G.AddOutfitLobbyVeh.subType = subType
    _G.AddOutfitLobbyVeh.resID = resID
    _G.AddOutfitLobbyVeh.insID = insID
    PERSIST.lobbyVehicleSubType = subType
    PERSIST.lobbyVehicleIns = insID
    PERSIST.lobbyVehicleResID = resID
    F.persistMarkDirty()
end

function F.resolveLobbyVehicle(slotMap)
    slotMap = slotMap or PERSIST.configVehicleSlots
    local L = _G.AddOutfitLobbyVeh or {}
    local st = tonumber(PERSIST.lobbyVehicleSubType) or tonumber(L.subType)
    local res = tonumber(PERSIST.lobbyVehicleResID) or tonumber(L.resID)
    if res and res > 0 then
        local ins = R.resToIns[res]
        if ins then
            if not st then st = tonumber(F.vehicleSubType(res)) end
            return res, ins, st
        end
    end
    local ins = tonumber(PERSIST.lobbyVehicleIns) or tonumber(L.insID)
    if ins and F.isInjectedIns(ins) then
        res = R.insToRes[ins] or res
        if not st and res then st = tonumber(F.vehicleSubType(res)) end
        return res, ins, st
    end
    if st and slotMap then
        local slots = slotMap[st] or slotMap[tostring(st)]
        local res = slots and tonumber(slots[1] or slots["1"])
        ins = res and R.resToIns[res]
        if ins then return res, ins, st end
    end
    local subTypes = {}
    for s in pairs(slotMap or {}) do
        local n = tonumber(s)
        if n then subTypes[#subTypes + 1] = n end
    end
    table.sort(subTypes)
    if subTypes[1] then
        st = subTypes[1]
        local slots = slotMap[st] or slotMap[tostring(st)]
        local res = slots and tonumber(slots[1] or slots["1"])
        ins = res and R.resToIns[res]
        if ins then return res, ins, st end
    end
    return nil, nil, nil
end

function F.syncLobbyVehicleResFromIns()
    if PERSIST.lobbyVehicleResID and PERSIST.lobbyVehicleResID > 0 then return end
    local ins = tonumber(PERSIST.lobbyVehicleIns)
    if ins and R.insToRes[ins] then
        PERSIST.lobbyVehicleResID = R.insToRes[ins]
        F.persistMarkDirty()
    end
end

function F.hasExplicitLobbyVehicle()
    local res = tonumber(PERSIST.lobbyVehicleResID)
    local st = tonumber(PERSIST.lobbyVehicleSubType)
    if F.isChassisLightId(res) or st == CHASSIS_LIGHT_SUB then return false end
    if res and res > 0 and not F.isVehicleRes(res) then return false end
    if res and res > 0 then return true end
    if (tonumber(PERSIST.lobbyVehicleIns) or 0) > 0 then return true end
    local L = _G.AddOutfitLobbyVeh
    if L and L.manual and ((tonumber(L.resID) or 0) > 0 or (tonumber(L.insID) or 0) > 0) then return true end
    return false
end

function F.shouldApplyLobbyFromConfig(silent)
    if not F.hasExplicitLobbyVehicle() then return false end
    local _, lobbyIns = F.resolveLobbyVehicle(PERSIST.configVehicleSlots)
    if not lobbyIns then return false end
    local cur = tonumber(DataMgr.vst_skin)
    if cur == lobbyIns then return false end
    return true
end

function F.reapplyVehicleSlotsFromConfig(silent)
    local slotMap = PERSIST.configVehicleSlots
    if not slotMap or not next(slotMap) then return false end
    if not F.applyVehicleSlotsFromConfigMap(slotMap) then return false end
    F.syncVehicleSlotsToDataMgr()
    F.notifyVehicleSlotUI()
    F.equipVehicleTypesFromConfig(slotMap)
    if F.shouldApplyLobbyFromConfig(silent) then
        local lobbyRes, lobbyIns = F.resolveLobbyVehicle(slotMap)
        if lobbyIns then
            F.applyLobbyVehicleDisplay(lobbyRes, lobbyIns, not silent)
        elseif not silent then
            pcall(F.applyVehicleSkinsToPC)
            F.perfInvalidateLobby()
        end
    end
    return true
end

function F.applyHallThemeDisplay(resID, insID)
    insID = tonumber(insID)
    resID = tonumber(resID)
    if not insID or not resID then return false end
    if not F.isInjectedIns(insID) then return false end
    if not F.isResourcesReady(resID) then
        F.requestResourceDownload(resID)
        return false
    end
    _G.AddOutfitApplyingTheme = true
    pcall(function()
        local HT = require("client.logic.lobby.hall_theme_utils")
        HT.ProcPutOnHallTheme({ res_id = resID, instid = insID }, nil)
    end)
    _G.AddOutfitApplyingTheme = false
    local cch = F.cache()
    cch.hallThemeRes, cch.hallThemeIns = resID, insID
    return true
end

function F.setHallThemeManual(resID, insID)
    insID = tonumber(insID)
    resID = tonumber(resID)
    if not insID or not F.isInjectedIns(insID) then return end
    if not resID then resID = R.insToRes[insID] end
    _G.AddOutfitLobbyTheme = _G.AddOutfitLobbyTheme or {}
    _G.AddOutfitLobbyTheme.manual = true
    _G.AddOutfitLobbyTheme.resID = resID
    _G.AddOutfitLobbyTheme.insID = insID
    PERSIST.hallThemeResID = resID
    PERSIST.hallThemeIns = insID
    local cch = F.cache()
    cch.hallThemeRes, cch.hallThemeIns = resID, insID
    F.persistMarkDirty()
end

function F.resolveHallTheme()
    local L = _G.AddOutfitLobbyTheme or {}
    local res = tonumber(PERSIST.hallThemeResID) or tonumber(L.resID)
    if res and R.resToIns[res] then return res, R.resToIns[res] end
    local ins = tonumber(PERSIST.hallThemeIns) or tonumber(L.insID)
    if ins and F.isInjectedIns(ins) then return R.insToRes[ins], ins end
    return nil, nil
end

function F.shouldApplyHallThemeFromConfig(silent)
    local _, ins = F.resolveHallTheme()
    if not ins then return false end
    local cur = nil
    pcall(function()
        local HT = require("client.logic.lobby.hall_theme_utils")
        cur = tonumber(HT.GetThemeInstId())
    end)
    if cur == ins then return false end
    if _G.AddOutfitLobbyTheme and _G.AddOutfitLobbyTheme.manual then return true end
    if silent and cur and cur > 0 and F.isInjectedIns(cur) then return false end
    return true
end

function F.putOnHallTheme(insID)
    insID = tonumber(insID)
    if not insID or not F.isInjectedIns(insID) then return false end
    local resID = R.insToRes[insID]
    if F.applyHallThemeDisplay(resID, insID) then
        F.setHallThemeManual(resID, insID)
        return true
    end
    return false
end

function F.reapplyHallThemeFromConfig(silent)
    if not F.shouldApplyHallThemeFromConfig(silent) then return false end
    local res, ins = F.resolveHallTheme()
    if not res or not ins then return false end
    return F.applyHallThemeDisplay(res, ins)
end

function F.syncVehicleCacheFromDataMgr()
    local cch = F.cache()
    cch.vehicleSlots = cch.vehicleSlots or {}
    local wd = require("client.slua.logic.wardrobe.wardrobe_data")
    for subType, slots in pairs(DataMgr.VehicleSlotList or {}) do
        subType = tonumber(subType)
        if subType and type(slots) == "table" then
            cch.vehicleSlots[subType] = cch.vehicleSlots[subType] or {}
            for idx, insID in pairs(slots) do
                idx, insID = tonumber(idx), tonumber(insID)
                if idx and insID and insID > 0 then
                    local res = R.insToRes[insID]
                    if not res then
                        pcall(function()
                            local d = wd:GetHallDepotItemDataByInsID(insID)
                            res = d and tonumber(d.resID)
                        end)
                    end
                    if res and res > 0 then
                        cch.vehicleSlots[subType][idx] = { resID = res, insID = insID }
                    end
                end
            end
        end
    end
end

function F.vehicleSubType(resID)
    local c = F.cfg(resID)
    return c and (c.ItemSubType or c.itemSubType)
end

function F.modifyInjectedVehicleSlot(insID, slotIndex, equip)
    insID = tonumber(insID)
    slotIndex = tonumber(slotIndex)
    if not insID or not slotIndex then return false end
    local resID = R.insToRes[insID]
    if not resID and insID >= INS_BASE then
        pcall(function()
            local wd = require("client.slua.logic.wardrobe.wardrobe_data")
            local d = wd:GetHallDepotItemDataByInsID(insID)
            resID = d and tonumber(d.resID or d.res_id)
        end)
    end
    if not resID then return false end
    local st = F.vehicleSubType(resID)
    if not st or tonumber(st) < 900 then return false end
    local cch = F.cache()
    cch.vehicleSlots = cch.vehicleSlots or {}
    cch.vehicleSlots[st] = cch.vehicleSlots[st] or {}
    if equip then
        for _, slots in pairs(cch.vehicleSlots) do
            for i, e in pairs(slots) do
                if e and tonumber(e.insID) == insID then slots[i] = nil end
            end
        end
        cch.vehicleSlots[st][slotIndex] = { resID = resID, insID = insID }
        PERSIST.configVehicleSlots = PERSIST.configVehicleSlots or {}
        PERSIST.configVehicleSlots[st] = PERSIST.configVehicleSlots[st] or {}
        PERSIST.configVehicleSlots[st][slotIndex] = resID
    else
        local e = cch.vehicleSlots[st][slotIndex]
        if e and tonumber(e.insID) == insID then
            cch.vehicleSlots[st][slotIndex] = nil
            if PERSIST.configVehicleSlots and PERSIST.configVehicleSlots[st] then
                PERSIST.configVehicleSlots[st][slotIndex] = nil
            end
        end
    end
    F.syncVehicleSlotsToDataMgr()
    if equip and slotIndex == 1 then
        DataMgr.vehicleSkinInsIDTable = DataMgr.vehicleSkinInsIDTable or {}
        DataMgr.vehicleSkinInsIDTable[st] = insID
        pcall(function()
            local TabSurveillance = require("client.slua.logic.wardrobe.tab_surveillance")
            TabSurveillance.VehicleChange()
        end)
    end
    F.persistMarkDirty()
    F.notifyVehicleSlotUI()
    return true
end

function F.buildVstInBattleFromSlots()
    local vst = {}
    local function insToRes(insID)
        insID = tonumber(insID)
        if not insID or insID <= 0 then return nil end
        local res = R.insToRes[insID]
        if res and res > 0 then return res end
        pcall(function()
            local wd = require("client.slua.logic.wardrobe.wardrobe_data")
            local d = wd:GetHallDepotItemDataByInsID(insID)
            res = d and tonumber(d.resID)
        end)
        if res and res > 0 then return res end
        if insID >= 1000000 and F.cfg(insID) then return insID end
        return nil
    end
    local function fillFromSlots(subType, slots)
        subType = tonumber(subType)
        if not subType or type(slots) ~= "table" then return end
        local resList = {}
        for idx = 1, 8 do
            local val = slots[idx] or slots[tostring(idx)]
            local res = insToRes(val)
            if not res and type(val) == "table" then
                res = tonumber(val.resID or val.res_id)
            end
            if res and res > 0 then resList[#resList + 1] = res end
        end
        if #resList > 0 then vst[subType] = resList end
    end
    for subType, slots in pairs(DataMgr.VehicleSlotList or {}) do
        fillFromSlots(subType, slots)
    end
    if not next(vst) then
        local cch = F.cache()
        for subType, slots in pairs(cch.vehicleSlots or {}) do
            local resList = {}
            for idx = 1, 8 do
                local e = slots[idx]
                local res = e and tonumber(e.resID)
                if res and res > 0 then resList[#resList + 1] = res end
            end
            if #resList > 0 then vst[tonumber(subType)] = resList end
        end
    end
    if not next(vst) then
        local bySub = {}
        for res, _ in pairs(R.resToIns) do
            res = tonumber(res)
            local c = F.cfg(res)
            local st = c and tonumber(F.subType(c))
            if res and st and st >= 900 then
                bySub[st] = bySub[st] or {}
                bySub[st][#bySub[st] + 1] = res
            end
        end
        for st, list in pairs(bySub) do
            table.sort(list)
            vst[st] = list
        end
    end
    return vst
end

function F.isVehicleSkinAllowed(skinId)
    skinId = tonumber(skinId)
    if not skinId or skinId <= 0 then return false end
    if F.isInjectedRes(skinId) then return true end
    for _, list in pairs(F.buildVstInBattleFromSlots()) do
        for _, res in ipairs(list) do
            if tonumber(res) == skinId then return true end
        end
    end
    if R.resToIns[skinId] then
        local c = F.cfg(skinId)
        local st = F.subType(c)
        if st and tonumber(st) >= 900 then return true end
    end
    return false
end

function F.isSkinInVehiclePCList(skinId)
    skinId = tonumber(skinId)
    if not skinId or skinId <= 0 then return false end
    local pc = F.getPC()
    if not slua.isValid(pc) or not pc.VehicleAvatarSkinList then return false end
    local UAvatarUtils = import("AvatarUtils")
    local shape = UAvatarUtils.GetVehicleShapeBySkinID(skinId)
    if shape and shape >= 0 then
        local entry = pc.VehicleAvatarSkinList:Get(shape)
        if entry and entry.SkinList then
            for _, id in pairs(entry.SkinList) do
                if tonumber(id) == skinId then return true end
            end
        end
    end
    return false
end

function F.shouldHandleVehicleSkinClick(resID)
    resID = tonumber(resID)
    if not resID or resID <= 0 then return false end
    return F.isVehicleSkinAllowed(resID) or F.isSkinInVehiclePCList(resID)
end

function F.getMatchVehicle()
    local found = nil
    pcall(function()
        local subs = SubsystemMgr:Get("VehicleControlUISubSystem")
        if subs and subs.GetVehicleUserComponent then
            local uuc = subs:GetVehicleUserComponent()
            if slua.isValid(uuc) and slua.isValid(uuc.Vehicle) then found = uuc.Vehicle end
        end
    end)
    if slua.isValid(found) then return found end
    local pc = F.getPC()
    if slua.isValid(pc) and pc.GetPlayerCharacterSafety then
        local char = pc:GetPlayerCharacterSafety()
        if slua.isValid(char) then
            if char.GetCurrentVehicle then
                local v = char:GetCurrentVehicle()
                if slua.isValid(v) then return v end
            end
            if char.CurrentVehicle and slua.isValid(char.CurrentVehicle) then
                return char.CurrentVehicle
            end
        end
    end
    return nil
end

function F.applyClientVehicleSkin(skinId, vehicle, pc)
    skinId = tonumber(skinId)
    if not skinId or skinId <= 0 then return false end
    pc = pc or F.getPC()
    vehicle = vehicle or F.getMatchVehicle()
    if not slua.isValid(vehicle) then return false end

    local UAvatarUtils = import("AvatarUtils")
    pcall(function()
        if slua.isValid(pc) then
            pc.ShowVehicleSkin = skinId
            local shapeType = UAvatarUtils.GetVehicleShapeBySkinID(skinId)
            if shapeType and shapeType >= 0 and pc.VehicleAvatarList then
                pc.VehicleAvatarList:Add(shapeType, skinId)
            end
        end
    end)

    local applied = false
    local av = nil
    pcall(function()
        if vehicle.GetAvatarComponent then av = vehicle:GetAvatarComponent() end
        if not slua.isValid(av) then av = vehicle.VehicleAvatarComponent_BP end
    end)

    if slua.isValid(av) then
        pcall(function() if av.bIsLobbyAvatar ~= nil then av.bIsLobbyAvatar = false end end)
        pcall(function() if av.CanChangeAvatar ~= nil then av.CanChangeAvatar = true end end)
        pcall(function()
            if slua.isValid(pc) and av.SetVehicleNetAvatarData then
                av:SetVehicleNetAvatarData(pc)
            end
        end)
        pcall(function()
            if av.ChangeItemAvatar then
                av:ChangeItemAvatar(skinId, false)
                applied = true
            elseif av.PreChangeVehicleAvatar then
                av:PreChangeVehicleAvatar(skinId)
                applied = true
            end
        end)
        pcall(function()
            if av.PostChangeItemAvatar then av:PostChangeItemAvatar(false) end
        end)
    end

    pcall(function()
        local battleCls = import("VehicleAvatarComponentBattleBase")
        local battleAv = vehicle:GetComponentByClass(battleCls)
        if slua.isValid(battleAv) then
            if battleAv.ChangeVehicleAvatar then
                battleAv:ChangeVehicleAvatar(skinId, false)
                applied = true
            end
            pcall(function()
                local VehiclePlateLicenseUtil = require("GameLua.Activity.Commercialize.GamePlay.Vehicle.VehiclePlateLicenseUtil")
                local uid = pc and pc.PlayerUID or 0
                local bTire = VehiclePlateLicenseUtil.NeedOpenHighTire(tonumber(uid), skinId)
                if battleAv.PreChangeHighTireLight then
                    battleAv:PreChangeHighTireLight(skinId, bTire)
                end
            end)
        end
    end)

    pcall(function()
        if vehicle.ChangeVehicleAvatar and slua.isValid(pc) then
            vehicle:ChangeVehicleAvatar(pc)
            applied = true
        end
    end)

    pcall(function() if vehicle.ForceNetUpdate then vehicle:ForceNetUpdate() end end)
    pcall(function() if slua.isValid(pc) and pc.ForceNetUpdate then pc:ForceNetUpdate() end end)
    return applied
end

function F.getVehicleSkinIds()
    local out, seen = {}, {}
    local function add(res)
        res = tonumber(res)
        if res and res > 0 and not seen[res] then
            seen[res] = true
            out[#out + 1] = res
        end
    end
    for _, list in pairs(F.buildVstInBattleFromSlots()) do
        for _, res in ipairs(list) do add(res) end
    end
    for res in pairs(R.resToIns) do
        local c = F.cfg(tonumber(res))
        local st = c and tonumber(F.subType(c))
        if st and st >= 900 then add(res) end
    end
    return out
end

function F.buildVehVst(skinIds)
    local bySub = {}
    for _, skinId in ipairs(skinIds or {}) do
        local subType = 961
        local ok, c = pcall(function() return CDataTable.GetTableData("Item", skinId) end)
        if ok and c and c.ItemSubType then subType = c.ItemSubType end
        bySub[subType] = bySub[subType] or {}
        bySub[subType][#bySub[subType] + 1] = skinId
    end
    return bySub
end

function F.directInjectVehicleSkinList(pc, skinIds)
    if not slua.isValid(pc) or not pc.VehicleAvatarSkinList then return end
    local UAvatarUtils = import("AvatarUtils")
    for _, skinId in ipairs(skinIds or {}) do
        local shapeType = nil
        pcall(function() shapeType = UAvatarUtils.GetVehicleShapeBySkinID(skinId) end)
        if shapeType and shapeType >= 0 then
            pcall(function() pc.VehicleAvatarList:Add(shapeType, skinId) end)
            local entry = pc.VehicleAvatarSkinList:Get(shapeType)
            if entry and entry.SkinList then
                pcall(function() entry.SkinList:Add(skinId) end)
            end
        end
    end
end

function F.mergeVstIntoPlayerInfo(playerInfo)
    if not playerInfo then return end
    F.syncVehicleCacheFromDataMgr()
    local vst = F.buildVehVst(F.getVehicleSkinIds())
    if not next(vst) then return end
    playerInfo.vst_in_battle = playerInfo.vst_in_battle or {}
    for subType, list in pairs(vst) do
        playerInfo.vst_in_battle[subType] = list
    end
    local first
    for _, list in pairs(vst) do first = list[1]; break end
    if first and first > 0 then playerInfo.vst_skin = first end
end

function F.applyVehicleSkinsToPC(pc)
    
    if not _G.LexusConfig.ModSkin then return false end
    
    pc = pc or F.getPC()
    if not slua.isValid(pc) then return false end
    local skinIds = F.getVehicleSkinIds()
    if #skinIds == 0 then return false end
    local vst = F.buildVehVst(skinIds)
    local avatarList, avatarSkinList = {}, {}
    for _, skinList in pairs(vst) do
        local itemArray = {}
        for _, resid in ipairs(skinList) do
            if resid and resid > 0 then
                itemArray[#itemArray + 1] = { ItemTableID = resid, Count = 1 }
                avatarList[#avatarList + 1] = { ItemTableID = resid, Count = 1 }
            end
        end
        if #itemArray > 0 then
            avatarSkinList[#avatarSkinList + 1] = { Items = itemArray }
        end
    end
    pcall(function() pc.bEnableFuzzyAvatarOnClient = false end)
    pcall(function() pc.ShowVehicleSkin = skinIds[1] end)
    if #avatarList > 0 then
        pcall(function()
            pc.InitialVehicleAvatarList = avatarList
            pc:InitVehicleAvatarList()
        end)
    end
    if #avatarSkinList > 0 then
        pcall(function()
            pc.InitialVehicleAvatarSkinList = avatarSkinList
            pc:InitVehicleAvatarSkinList()
        end)
    end
    F.directInjectVehicleSkinList(pc, skinIds)
    return true
end

function F.serverChangeVehicleAvatar(skinId, pc)
    skinId = tonumber(skinId)
    if not skinId or skinId <= 0 then return false end
    pc = pc or F.getPC()
    if not slua.isValid(pc) then return false end

    F.applyVehicleSkinsToPC(pc)

    pcall(function()
        pc.ShowVehicleSkin = skinId
        local UAvatarUtils = import("AvatarUtils")
        local shapeType = UAvatarUtils.GetVehicleShapeBySkinID(skinId)
        if shapeType and shapeType >= 0 and pc.VehicleAvatarList then
            pc.VehicleAvatarList:Add(shapeType, skinId)
        end
        F.directInjectVehicleSkinList(pc, { skinId })
    end)

    local ok = false
    pcall(function()
        if pc.ServerChangeVehicleAvatar then
            pc:ServerChangeVehicleAvatar(skinId)
            ok = true
        end
    end)

    pcall(function()
        if pc.PlayerState and slua.isValid(pc.PlayerState) then
            pc.PlayerState.nVst_skin = skinId
        end
    end)

    pcall(function() pc:ForceNetUpdate() end)
    return ok
end

_G.AddOutfitVehSel = _G.AddOutfitVehSel or { override = nil, overrideVehicle = nil, byShape = {} }
local VEHSEL = _G.AddOutfitVehSel
_G.AddOutfitLobbyVeh = _G.AddOutfitLobbyVeh or { manual = false, subType = nil, resID = nil, insID = nil }
local _vehTickLastApply = 0
local VEH_SWITCH_EFFECT_ID = 7303001

function F.prepVehicleSwitchEffect(av, vehicle)
    if not slua.isValid(av) then return end
    if not F.isInRealMatch() then
        pcall(function() av.curSwitchEffectId = 0 end)
        return
    end
    pcall(function()
        av.curSwitchEffectId = VEH_SWITCH_EFFECT_ID
        local defaultId = 0
        pcall(function() defaultId = tonumber(av:GetDefaultAvatarID()) or 0 end)
        local curId = 0
        if slua.isValid(vehicle) then
            pcall(function() curId = tonumber(vehicle.GetAvatarId and vehicle:GetAvatarId()) or 0 end)
            if curId <= 0 then
                pcall(function() curId = tonumber(vehicle.ClientUsedAvatarID) or 0 end)
            end
        end
        if curId <= 0 then curId = defaultId end
        if not av.lastEquipedAvatarId or av.lastEquipedAvatarId <= 0 then
            av.lastEquipedAvatarId = curId > 0 and curId or defaultId
        end
    end)
end

function F.isParachuteRes(resID)
    return F.subType(F.cfg(tonumber(resID))) == PARACHUTE_SUB
end

function F.isGlideRes(resID)
    resID = tonumber(resID)
    if not resID then return false end
    local st = F.subType(F.cfg(resID))
    if GLIDER_SUBS[st] then return true end
    local ok, r = pcall(function()
        local MDH = require("client.logic.avatar.ModelDisplayTypeHelper")
        if MDH.IsGlideByItemID and MDH.IsGlideByItemID(resID) then return true end
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        return wd.IsGlideType(st)
    end)
    return ok and r == true
end

function F.isVehicleRes(resID)
    resID = tonumber(resID)
    if not resID or F.isChassisLightId(resID) then return false end
    local st = tonumber(F.subType(F.cfg(resID)))
    return st and st >= 900 and st < 7000 and st ~= CHASSIS_LIGHT_SUB
end

function F.ensureInjectedItemAlive(entity, resID, insID)
    entity = entity or F.getEntity()
    insID = tonumber(insID) or (resID and R.resToIns[tonumber(resID)])
    resID = tonumber(resID) or (insID and R.insToRes[insID])
    if not entity or not insID then return end
    pcall(function()
        local d = entity:GetDataByInsID(insID)
        if d then
            d.expire_ts = 0
            d.expireTS = 0
            d.valid_hours = 0
        end
    end)
end

function F.sanitizeAllInjectedExpire()
    local entity = F.getEntity()
    if not entity then return end
    for res, ins in pairs(R.resToIns) do
        F.ensureInjectedItemAlive(entity, res, ins)
    end
end

function F.putOnVehicle(insID)
    insID = tonumber(insID)
    if not insID then return false end
    local resID = R.insToRes[insID]
    if not resID or not F.isVehicleRes(resID) then return false end
    F.ensureInjectedItemAlive(nil, resID, insID)
    if not F.isResourcesReady(resID) then
        F.requestResourceDownload(resID)
        return false
    end
    local item = {
        res_id = resID, resID = resID,
        instid = insID, ins_id = insID, insID = insID,
        expire_ts = 0, expireTS = 0, count = 1,
    }
    local WRH = require("client.network.Protocol.WardRobeHandler")
    WRH.on_depot_put_on_rsp(NET_OK, item, nil, 1, insID, 0)
    F.setLobbyVehicleManual(F.vehicleSubType(resID), resID, insID)
    pcall(function()
        local TabSurveillance = require("client.slua.logic.wardrobe.tab_surveillance")
        TabSurveillance.VehicleChange()
    end)
    pcall(function()
        if EventSystem and EVENTTYPE_WARDROBE and EVENTID_WARDROBE_UPDATE_ITEM_LIST then
            EventSystem:postEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_ITEM_LIST)
        end
    end)
    return true
end

function F.isChassisLightId(id)
    return CHASSIS_LIGHT_IDS[tonumber(id)] == true
end

function F.getDesiredChassisLight(vehicleSkinId)
    vehicleSkinId = tonumber(vehicleSkinId)
    local map = PERSIST.configChassisLightMap
    if vehicleSkinId and map and map[vehicleSkinId] then
        local v = tonumber(map[vehicleSkinId])
        if F.isChassisLightId(v) then return v end
    end
    local def = tonumber(PERSIST.configChassisLight) or DEFAULT_CHASSIS_LIGHT
    return F.isChassisLightId(def) and def or DEFAULT_CHASSIS_LIGHT
end

function F.saveChassisLight(vehicleSkinId, lightId)
    vehicleSkinId = tonumber(vehicleSkinId)
    lightId = tonumber(lightId)
    if not F.isChassisLightId(lightId) then return end
    PERSIST.configChassisLightMap = PERSIST.configChassisLightMap or {}
    if vehicleSkinId and vehicleSkinId > 0 then
        PERSIST.configChassisLightMap[vehicleSkinId] = lightId
    else
        PERSIST.configChassisLight = lightId
    end
    F.requestResourceDownload(lightId)
    F.persistMarkDirty()
end

function F.getVehicleLicenseComp(vehicle)
    if not slua.isValid(vehicle) then return nil end
    local lic = nil
    pcall(function()
        if vehicle.GetLicenseComponent then lic = vehicle:GetLicenseComponent() end
    end)
    if slua.isValid(lic) then return lic end
    pcall(function() lic = vehicle.BP_Lobby_VehicleLicenseComponent end)
    if slua.isValid(lic) then return lic end
    pcall(function()
        local cls = import("VehicleLicenseNumberComponent")
        lic = vehicle:GetComponentByClass(cls)
    end)
    return slua.isValid(lic) and lic or nil
end

function F.applyVehicleChassisLight(vehicle, skinId, lightId)
    
    if _G.LexusConfig and _G.LexusConfig.ModSkin == false then return false end 
    
    skinId = tonumber(skinId)
    lightId = tonumber(lightId) or F.getDesiredChassisLight(skinId)
    if not F.isChassisLightId(lightId) then return false end
    if not slua.isValid(vehicle) then return false end
    if skinId and skinId > 0 then
        F.requestResourceDownload(skinId)
    end
    F.requestResourceDownload(lightId)
    local applied = false
    pcall(function()
        if vehicle.SetChassisLightShowData then
            vehicle:SetChassisLightShowData(lightId)
            applied = true
        end
    end)
    local lic = F.getVehicleLicenseComp(vehicle)
    if not slua.isValid(lic) then return applied end
    pcall(function()
        local vid = skinId
        if not vid or vid <= 0 then
            pcall(function()
                if vehicle.GetAvatarId then vid = tonumber(vehicle:GetAvatarId()) end
            end)
        end
        if not vid or vid <= 0 then
            pcall(function() vid = tonumber(lic.LicensePlate and lic.LicensePlate.ItemID) end)
        end
        if vid and vid > 0 then
            lic.curVehicleAvatarId = vid
            if lic.ChangeNetData_ItemID then
                lic:ChangeNetData_ItemID(vid)
            elseif lic.LicensePlate then
                lic.LicensePlate.ItemID = vid
            end
        end
        if lic.LicensePlate then
            lic.LicensePlate.ChassisLightId = lightId
        end
        if lic.SetChassisLightData and vid and vid > 0 then
            lic:SetChassisLightData(vid, lightId)
        elseif lic.PreChangeChassisLight then
            lic:PreChangeChassisLight()
        end
        applied = true
    end)
    return applied
end

function F.scheduleChassisLightApply(vehicle, skinId)
    skinId = tonumber(skinId)
    local vref = slua.isValid(vehicle) and vehicle or nil
    local function try()
        local v = slua.isValid(vref) and vref or F.getCurrentVehicleForSkin()
        if slua.isValid(v) then
            F.applyVehicleChassisLight(v, skinId)
        end
    end
    F.later(0.4, try)
    F.later(1.1, try)
end

function F.getVehicleShape(vehicle)
    if not slua.isValid(vehicle) then return nil end
    local shape = vehicle.VehicleShapeType
    if shape and tonumber(shape) >= 0 then return tonumber(shape) end
    pcall(function()
        local UAvatarUtils = import("AvatarUtils")
        local defId = vehicle.AvatarDefaultCfg and vehicle.AvatarDefaultCfg.TypeSpecificID
        if defId and tonumber(defId) > 0 then
            shape = UAvatarUtils.GetVehicleShapeBySkinID(tonumber(defId))
        end
    end)
    return shape and tonumber(shape) >= 0 and tonumber(shape) or nil
end

function F.getDesiredVehicleSkinForShape(shape)
    shape = tonumber(shape)
    if not shape or shape < 0 then return nil end
    F.syncVehicleCacheFromDataMgr()
    local UAvatarUtils = import("AvatarUtils")
    local vst = F.buildVstInBattleFromSlots()
    for _, list in pairs(vst) do
        local skin = list and tonumber(list[1])
        if skin and skin > 0 then
            local s = UAvatarUtils.GetVehicleShapeBySkinID(skin)
            if s == shape then return skin end
        end
    end
    local pc = F.getPC()
    if slua.isValid(pc) and pc.VehicleAvatarList then
        local skin = tonumber(pc.VehicleAvatarList:Get(shape))
        if skin and skin > 0 then return skin end
    end
    return nil
end

function F.getVehicleAvatarComp(vehicle)
    if not slua.isValid(vehicle) then return nil end
    local av = nil
    pcall(function() av = vehicle.VehicleAvatar end)
    if slua.isValid(av) then return av end
    pcall(function() if vehicle.GetAvatarComponent then av = vehicle:GetAvatarComponent() end end)
    if slua.isValid(av) then return av end
    pcall(function() av = vehicle.VehicleAvatarComponent_BP end)
    if slua.isValid(av) then return av end
    return nil
end

function F.getCurrentVehicleForSkin()
    local char = F.getLocalChar()
    if char and slua.isValid(char) then
        local v = nil
        pcall(function() v = char.CurrentVehicle end)
        if slua.isValid(v) then return v end
    end
    return F.getMatchVehicle()
end

function F.forceVehicleAvatar(skinId, vehicle)
    
    if not _G.LexusConfig.ModSkin then return false end
    
    skinId = tonumber(skinId)
    if not skinId or skinId <= 0 then return false end
    if not F.isResourcesReady(skinId) then
        F.requestResourceDownload(skinId)
        return false
    end
    vehicle = slua.isValid(vehicle) and vehicle or F.getCurrentVehicleForSkin()
    if not slua.isValid(vehicle) then return false end
    local av = F.getVehicleAvatarComp(vehicle)
    if not slua.isValid(av) then return false end
    local applied = false
    F.prepVehicleSwitchEffect(av, vehicle)
    pcall(function() if av.CanChangeAvatar ~= nil then av.CanChangeAvatar = true end end)
    pcall(function()
        av:ChangeItemAvatar(skinId, true)
        applied = true
        _G.CurrentEquipVehicleID = skinId
    end)
    if applied then F.scheduleChassisLightApply(vehicle, skinId) end
    return applied
end

function F.vehicleAvatarTemper()
    local vehicle = F.getCurrentVehicleForSkin()
    if not slua.isValid(vehicle) then return end
    local av = F.getVehicleAvatarComp(vehicle)
    if not slua.isValid(av) then return end

    local defaultId = 0
    pcall(function() defaultId = tonumber(av:GetDefaultAvatarID()) or 0 end)
    if defaultId <= 0 then return end

    local shape = nil
    pcall(function() shape = tonumber(import("AvatarUtils").GetVehicleShapeBySkinID(defaultId)) end)

    local skinId = nil
    if VEHSEL.override and slua.isValid(VEHSEL.overrideVehicle) and VEHSEL.overrideVehicle == vehicle then
        skinId = VEHSEL.override
    end
    if not skinId and shape then skinId = VEHSEL.byShape[shape] end
    if not skinId then skinId = F.getDesiredVehicleSkinForShape(shape) end
    skinId = tonumber(skinId)
    if not skinId or skinId <= 0 or skinId == defaultId then return end

    local cur = 0
    pcall(function() cur = tonumber(vehicle.GetAvatarId and vehicle:GetAvatarId()) or 0 end)
    if cur <= 0 then
        pcall(function() cur = tonumber(vehicle.GetVehicleSkinItemID and vehicle:GetVehicleSkinItemID()) or 0 end)
    end
    if cur == skinId then return end

    F.forceVehicleAvatar(skinId, vehicle)
end

function F.vehicleSkinTick()
    
    if not _G.LexusConfig.ModSkin then return end

    F.vehicleAvatarTemper()

    pcall(function()
        local char = F.getLocalChar()
        if char then F.matchApplyFaceWear(char) end
    end)

    local now = os.clock()
    if now - _vehTickLastApply < 5.0 then return end
    _vehTickLastApply = now
    F.applyVehicleSkinsToPC()
end

function F.startVehicleSkinTicker()
    pcall(function()
        if not _ticker then return end
        if _G.AddOutfitVehTickerId then return end
        if _ticker.AddTimerLoop then
            _G.AddOutfitVehTickerId = _ticker.AddTimerLoop(1.0, function()
                local fn = _G.AddOutfit and _G.AddOutfit.vehicleSkinTick
                if fn then pcall(fn) end
            end, -1, 1.0)
        end
    end)
end

function F.matchApplyVehicleSkin(skinId)
    skinId = tonumber(skinId)
    if not skinId or skinId <= 0 then return false end

    local vehicle = F.getCurrentVehicleForSkin()

    VEHSEL.override = skinId
    VEHSEL.overrideVehicle = slua.isValid(vehicle) and vehicle or nil

    pcall(function()
        local UAvatarUtils = import("AvatarUtils")
        local shape = tonumber(UAvatarUtils.GetVehicleShapeBySkinID(skinId))
        if shape and shape >= 0 then VEHSEL.byShape[shape] = skinId end
        local av = F.getVehicleAvatarComp(vehicle)
        if slua.isValid(av) then
            local defaultId = tonumber(av:GetDefaultAvatarID()) or 0
            if defaultId > 0 then
                local defShape = tonumber(UAvatarUtils.GetVehicleShapeBySkinID(defaultId))
                if defShape and defShape >= 0 then VEHSEL.byShape[defShape] = skinId end
            end
        end
    end)

    F.applyVehicleSkinsToPC(F.getPC())
    local ok = F.forceVehicleAvatar(skinId, vehicle)
    F.startVehicleSkinTicker()
    return ok
end

function F.autoApplyVehicleSkinOnEnter(vehicle)
    
    if not _G.LexusConfig.ModSkin then return end
    
    if not slua.isValid(vehicle) then return end
    F.syncVehicleCacheFromDataMgr()
    F.applyVehicleSkinsToPC(F.getPC())
    F.startVehicleSkinTicker()
    F.later(0.35, function() pcall(F.vehicleAvatarTemper) end)
    F.later(0.9, function() pcall(F.vehicleAvatarTemper) end)
    F.later(0.5, function()
        local skinId = nil
        pcall(function() skinId = tonumber(vehicle.GetAvatarId and vehicle:GetAvatarId()) end)
        F.scheduleChassisLightApply(vehicle, skinId)
    end)
end

local function GetOutfitConfigPaths(fileName)
    local paths = {
        "//storage/emulated/0/Android/data/com.tencent.ig/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/Paks/" .. fileName,
        "//storage/emulated/0/Android/data/com.vng.pubgmobile/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/Paks/" .. fileName,
        "//storage/emulated/0/Android/data/com.pubg.krmobile/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/Paks/" .. fileName,
        "//storage/emulated/0/Android/data/com.rekoo.pubgm/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/Paks/" .. fileName,
        "//storage/emulated/0/Android/data/com.pubg.imobile/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/Paks/" .. fileName,
        "/Documents/ShadowTrackerExtra/Saved/Paks/" .. fileName,
        "/Documents/ShadowTrackerExtra/Saved/Paks/puffer_temp/" .. fileName,
        "ShadowTrackerExtra/Saved/Paks/" .. fileName,
        "../../ShadowTrackerExtra/Saved/Paks/" .. fileName
    }
    pcall(function()
        if os and os.getenv then
            local homeDir = os.getenv("HOME")
            if homeDir and homeDir ~= "" then
                table.insert(paths, 1, homeDir .. "/Documents/ShadowTrackerExtra/Saved/Paks/" .. fileName)
            end
        end
    end)
    return paths
end

local CONFIG_PATHS = GetOutfitConfigPaths("RLFLYv13_outfit.json")

local PERSIST_SLOTS = {
    { "outfit", "outfitRes", "outfitIns", "AddOutfitLastLobbyOutfitRes" },
    { "tshirt", "tshirtRes", "tshirtIns", "AddOutfitLastLobbyTshirtRes" },
    { "pants",  "pantsRes",  "pantsIns",  "AddOutfitLastLobbyPantsRes"  },
    { "shoes",  "shoesRes",  "shoesIns",  "AddOutfitLastLobbyShoesRes"  },
    { "hat",    "hatRes",    "hatIns",    "AddOutfitLastLobbyHatRes"    },
    { "mask",   "maskRes",   "maskIns",   "AddOutfitLastLobbyMaskRes"   },
    { "glass",  "glassRes",  "glassIns",  "AddOutfitLastLobbyGlassRes"  },
    { "bag",    "bagRes",    "bagIns",    "AddOutfitLastLobbyBagRes"    },
    { "helmet", "helmetRes", "helmetIns", "AddOutfitLastLobbyHelmetRes" },
    { "parachute", "parachuteRes", "parachuteIns", "AddOutfitLastLobbyParachuteRes" },
    { "glider", "gliderRes", "gliderIns", "AddOutfitLastLobbyGliderRes" },
    { "gloves", "glovesRes", "glovesIns", "AddOutfitLastLobbyGlovesRes" },
}

function F.isPersistableWearRes(resID)
    resID = tonumber(resID)
    if not resID or resID <= 0 then return false end
    if F.isInjectedRes(resID) then return true end
    if F.isParachuteRes(resID) or F.isGlideRes(resID) then return true end
    if PERSIST.configSlots then
        for _, v in pairs(PERSIST.configSlots) do
            if tonumber(v) == resID then return true end
        end
    end
    return false
end

function F.persistRememberSlot(slotName, resID)
    slotName = slotName and tostring(slotName)
    resID = tonumber(resID)
    if not slotName or not resID or resID <= 0 then return end
    PERSIST.configSlots = PERSIST.configSlots or {}
    PERSIST.configSlots[slotName] = resID
end

function F.persistForgetSlot(slotName)
    if PERSIST.configSlots and slotName then
        PERSIST.configSlots[tostring(slotName)] = nil
    end
end

function F.persistLoadSlotsFromSaved(saved)
    if type(saved) ~= "table" then return end
    PERSIST.configSlots = PERSIST.configSlots or {}
    for _, s in ipairs(PERSIST_SLOTS) do
        local res = tonumber(saved[s[1]])
        if res and res > 0 then PERSIST.configSlots[s[1]] = res end
    end
    F.applyPersistSlotsToCache()
end

function F.resolveInsForRes(resID)
    resID = tonumber(resID)
    if not resID or resID <= 0 then return nil end
    if R.resToIns[resID] then return R.resToIns[resID] end
    local ins
    pcall(function()
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local list = wd.GetHallDepotItemListByResID and wd:GetHallDepotItemListByResID(resID)
        if list then
            for _, v in pairs(list) do
                local id = tonumber(v.insID or v.instid or v.ins_id)
                if id and id > 0 then ins = id break end
            end
        end
        if not ins then
            local d = wd.GetValidHallDepotItemDataByInsID and wd:GetValidHallDepotItemDataByInsID(resID)
            if not d and wd.GetHallDepotItemDataByResID then
                d = wd:GetHallDepotItemDataByResID(resID)
            end
            if d then ins = tonumber(d.insID or d.instid or d.ins_id) end
        end
    end)
    return ins
end

function F.applyPersistSlotsToCache()
    if not PERSIST.configSlots then return end
    local cch = F.cache()
    for _, s in ipairs(PERSIST_SLOTS) do
        local slotName, cacheResKey, cacheInsKey, globalKey = s[1], s[2], s[3], s[4]
        local res = tonumber(PERSIST.configSlots[slotName])
        if res and res > 0 then
            cch[cacheResKey] = res
            _G[globalKey] = res
            local ins = F.resolveInsForRes(res)
            if ins and ins > 0 then cch[cacheInsKey] = ins end
        end
    end
end

function F.getDesiredGliderRes()
    F.applyPersistSlotsToCache()
    local r = tonumber(PERSIST.configSlots and PERSIST.configSlots.glider)
    if r and r > 0 then return r end
    F.syncAirborneCacheFromLobby()
    return F.getDesiredWear("gliderRes", "gliderRes", "AddOutfitLastLobbyGliderRes")
end

function F.getDesiredParachuteRes()
    F.applyPersistSlotsToCache()
    local r = tonumber(PERSIST.configSlots and PERSIST.configSlots.parachute)
    if r and r > 0 then return r end
    F.syncAirborneCacheFromLobby()
    return F.getDesiredWear("parachuteRes", "parachuteRes", "AddOutfitLastLobbyParachuteRes")
end

function F.getAvatarComp2(char)
    if not char or not slua.isValid(char) then return nil end
    local comp
    pcall(function()
        if char.getAvatarComponent2 then
            comp = char:getAvatarComponent2()
        end
        if (not comp or not slua.isValid(comp)) and char.AvatarComponent2 then
            comp = char.AvatarComponent2
        end
        if (not comp or not slua.isValid(comp)) and char.CharacterAvatarComp2_BP then
            comp = char.CharacterAvatarComp2_BP
        end
    end)
    return comp
end

function F.isCharacterAirborne(char)
    if not char or not slua.isValid(char) then return false end
    local ok, r = pcall(function()
        local EParachuteState = import("EParachuteState")
        local st = char.ParachuteState
        return st and st ~= EParachuteState.PS_None
    end)
    return ok and r == true
end

function F.reapplyWeaponsFromConfig()
    local wmap = F.sanitizeConfigWeapons(PERSIST.configWeapons)
    local dropped = false
    for k in pairs(PERSIST.configWeapons or {}) do
        if not wmap[tonumber(k) or k] then dropped = true break end
    end
    PERSIST.configWeapons = wmap
    if dropped then F.persistMarkDirty() end
    if not next(wmap) then return false end
    local cch = F.cache()
    local any = false
    for wid, res in pairs(wmap) do
        wid, res = tonumber(wid), tonumber(res)
        local ins = res and R.resToIns[res]
        if wid and ins and F.isInjectedIns(ins) then
            cch.weapons[wid] = { resID = res, insID = ins }
            if F.equipWeaponSkin(wid, ins) then
                any = true
            else
                F.syncWeaponArmorySilent(wid, ins)
            end
        end
    end
    return any
end

function F.persistEncode()
    local cch = F.cache()
    local parts = {}
    for _, s in ipairs(PERSIST_SLOTS) do
        local res = tonumber(PERSIST.configSlots and PERSIST.configSlots[s[1]])
            or tonumber(cch[s[2]])
        if res and res > 0 and F.isPersistableWearRes(res) then
            parts[#parts + 1] = string.format('  "%s": %d', s[1], res)
        end
    end
    local wparts = {}
    local wmap = {}
    for wid, res in pairs(F.sanitizeConfigWeapons(PERSIST.configWeapons)) do
        wmap[wid] = res
    end
    for wid, w in pairs(cch.weapons or {}) do
        local res = w and tonumber(w.resID)
        wid = tonumber(wid)
        if F.isValidWeaponPersistEntry(wid, res) then wmap[wid] = res end
    end
    for wid, res in pairs(wmap) do
        wparts[#wparts + 1] = string.format('    "%d": %d', wid, res)
    end
    table.sort(wparts)
    parts[#parts + 1] = '  "weapons": {\n' .. table.concat(wparts, ",\n") .. "\n  }"
    local vparts = {}
    local function appendVehicleSlots(src)
        for subType, slots in pairs(src or {}) do
            local sparts = {}
            if type(slots) == "table" then
                for idx, val in pairs(slots) do
                    local res = type(val) == "table" and tonumber(val.resID) or tonumber(val)
                    if res and res > 0 then
                        sparts[#sparts + 1] = string.format('      "%d": %d', tonumber(idx), res)
                    end
                end
            end
            table.sort(sparts)
            if #sparts > 0 then
                vparts[#vparts + 1] = string.format('    "%d": {\n%s\n    }', tonumber(subType), table.concat(sparts, ",\n"))
            end
        end
    end
    local hasCacheSlots = false
    for _ in pairs(cch.vehicleSlots or {}) do hasCacheSlots = true; break end
    if hasCacheSlots then
        appendVehicleSlots(cch.vehicleSlots)
    elseif PERSIST.configVehicleSlots then
        appendVehicleSlots(PERSIST.configVehicleSlots)
    end
    local mparts = {}
    if DataMgr and DataMgr.MotionSlotList then
        for i, ins in ipairs(DataMgr.MotionSlotList) do
            ins = tonumber(ins)
            if ins and ins > 0 and F.isInjectedIns(ins) then
                local res = R.insToRes[ins]
                if res then mparts[#mparts+1] = string.format('      "%d": %d', i, res) end
            end
        end
    end
    if #mparts > 0 then
        parts[#parts + 1] = '  "motions": {\n' .. table.concat(mparts, ",\n") .. "\n  }"
    end
    if PERSIST.lobbyVehicleSubType and PERSIST.lobbyVehicleSubType > 0
        and PERSIST.lobbyVehicleSubType ~= CHASSIS_LIGHT_SUB
        and not F.isChassisLightId(PERSIST.lobbyVehicleResID)
        and F.isVehicleRes(PERSIST.lobbyVehicleResID) then
        parts[#parts + 1] = string.format('  "lobbyVehicleSubType": %d', PERSIST.lobbyVehicleSubType)
    end
    if PERSIST.lobbyVehicleResID and PERSIST.lobbyVehicleResID > 0
        and F.isVehicleRes(PERSIST.lobbyVehicleResID) then
        parts[#parts + 1] = string.format('  "lobbyVehicleResID": %d', PERSIST.lobbyVehicleResID)
    end
    if PERSIST.lobbyVehicleIns and PERSIST.lobbyVehicleIns > 0
        and F.isVehicleRes(PERSIST.lobbyVehicleResID or R.insToRes[PERSIST.lobbyVehicleIns]) then
        parts[#parts + 1] = string.format('  "lobbyVehicleIns": %d', PERSIST.lobbyVehicleIns)
    end
    local hres = tonumber(cch.hallThemeRes) or tonumber(PERSIST.hallThemeResID)
    if hres and hres > 0 and F.isInjectedRes(hres) then
        parts[#parts + 1] = string.format('  "hallTheme": %d', hres)
    end
    local cl = tonumber(PERSIST.configChassisLight)
    if F.isChassisLightId(cl) then
        parts[#parts + 1] = string.format('  "chassisLight": %d', cl)
    end
    local cmap = PERSIST.configChassisLightMap
    if cmap and next(cmap) then
        local cparts = {}
        for vid, lid in pairs(cmap) do
            vid, lid = tonumber(vid), tonumber(lid)
            if vid and vid > 0 and F.isChassisLightId(lid) then
                cparts[#cparts + 1] = string.format('    "%d": %d', vid, lid)
            end
        end
        table.sort(cparts)
        if #cparts > 0 then
            parts[#parts + 1] = '  "chassisLightMap": {\n' .. table.concat(cparts, ",\n") .. "\n  }"
        end
    end
    return "{\n" .. table.concat(parts, ",\n") .. "\n}\n"
end

function F.persistWrite(txt)
    if not (io and io.open) then return false end
    if PERSIST.path then
        local f
        pcall(function() f = io.open(PERSIST.path, "w") end)
        if f then f:write(txt) f:close() return true end
        PERSIST.path = nil
    end
    for _, p in ipairs(CONFIG_PATHS) do
        local f
        pcall(function() f = io.open(p, "w") end)
        if not f then
            pcall(function()
                local dir = p:match("^(.*)/[^/]+$")
                if dir and os and os.execute then os.execute('mkdir -p "' .. dir .. '"') end
            end)
            pcall(function() f = io.open(p, "w") end)
        end
        if f then
            f:write(txt) f:close()
            PERSIST.path = p
            return true
        end
    end
    return false
end

function F.persistFlush()
    if not PERSIST.dirty then return end
    PERSIST.dirty = false
    pcall(function()
        local txt = F.persistEncode()
        if txt == PERSIST.lastWritten then return end
        if F.persistWrite(txt) then
            PERSIST.lastWritten = txt
        end
    end)
end

F.persistMarkDirty = function()
    PERSIST.dirty = true
    if PERSIST.scheduled then return end
    PERSIST.scheduled = true
    F.later(2.0, function()
        PERSIST.scheduled = false
        F.persistFlush()
    end)
end

function F.persistParse(txt)
    if not txt or #txt == 0 then return nil end
    local out = { weapons = {}, vehicleSlots = {} }
    local parsed = false
    pcall(function()
        local t = json and json.decode and json.decode(txt)
        if type(t) == "table" then
            for k, v in pairs(t) do
                if k == "weapons" and type(v) == "table" then
                    for wk, wv in pairs(v) do
                        local wid, res = tonumber(wk), tonumber(wv)
                        if F.isValidWeaponPersistEntry(wid, res) then out.weapons[wid] = res end
                    end
                elseif k == "vehicleSlots" and type(v) == "table" then
                    for stk, slotMap in pairs(v) do
                        local st = tonumber(stk)
                        if st then
                            out.vehicleSlots[st] = out.vehicleSlots[st] or {}
                            for idxStr, res in pairs(slotMap) do
                                local idx, r = tonumber(idxStr), tonumber(res)
                                if idx and r and r > 0 then out.vehicleSlots[st][idx] = r end
                            end
                        end
                    end
                elseif k == "motions" and type(v) == "table" then
                    out.motions = {}
                    for mk, mv in pairs(v) do
                        local slot = tonumber(mk)
                        local res = tonumber(mv)
                        if slot and res and res > 0 then out.motions[slot] = res end
                    end
                else
                    local n = tonumber(v)
                    if n and n > 0 then out[k] = n end
                end
            end
            parsed = true
        end
    end)
    if not parsed then
        for k, v in txt:gmatch('"([%w_]+)"%s*:%s*(%d+)') do
            local n = tonumber(v)
            if n and n > 0 then
                local wid = tonumber(k)
                if wid and F.isValidWeaponPersistEntry(wid, n) then
                    out.weapons[wid] = n
                elseif not wid then
                    out[k] = n
                end
            end
        end
    end
    return out
end

function F.persistLoadFromDisk()
    if not (io and io.open) then return end
    pcall(function()
        for _, p in ipairs(CONFIG_PATHS) do
            local f
            pcall(function() f = io.open(p, "r") end)
            if f then
                local txt = f:read("*a")
                f:close()
                PERSIST.path = p
                PERSIST.lastWritten = txt
                PERSIST.loaded = F.persistParse(txt)
                F.persistLoadSlotsFromSaved(PERSIST.loaded)
                if PERSIST.loaded and PERSIST.loaded.vehicleSlots then
                    PERSIST.configVehicleSlots = PERSIST.loaded.vehicleSlots
                end
                if PERSIST.loaded and PERSIST.loaded.weapons then
                    local raw = PERSIST.loaded.weapons
                    PERSIST.configWeapons = F.sanitizeConfigWeapons(raw)
                    if next(raw) and not next(PERSIST.configWeapons) then
                        F.persistMarkDirty()
                    elseif next(raw) then
                        for wid, res in pairs(raw) do
                            if not F.isValidWeaponPersistEntry(tonumber(wid), tonumber(res)) then
                                F.persistMarkDirty()
                                break
                            end
                        end
                    end
                end
                PERSIST.lobbyVehicleSubType = tonumber(PERSIST.loaded and PERSIST.loaded.lobbyVehicleSubType)
                PERSIST.lobbyVehicleResID = tonumber(PERSIST.loaded and PERSIST.loaded.lobbyVehicleResID)
                PERSIST.lobbyVehicleIns = tonumber(PERSIST.loaded and PERSIST.loaded.lobbyVehicleIns)
                if PERSIST.lobbyVehicleSubType or PERSIST.lobbyVehicleIns or PERSIST.lobbyVehicleResID then
                    if F.isChassisLightId(PERSIST.lobbyVehicleResID)
                        or PERSIST.lobbyVehicleSubType == CHASSIS_LIGHT_SUB
                        or not F.isVehicleRes(PERSIST.lobbyVehicleResID) then
                        PERSIST.lobbyVehicleSubType = nil
                        PERSIST.lobbyVehicleResID = nil
                        PERSIST.lobbyVehicleIns = nil
                    else
                        _G.AddOutfitLobbyVeh = _G.AddOutfitLobbyVeh or {}
                        _G.AddOutfitLobbyVeh.manual = true
                        _G.AddOutfitLobbyVeh.subType = PERSIST.lobbyVehicleSubType
                        _G.AddOutfitLobbyVeh.resID = PERSIST.lobbyVehicleResID
                        _G.AddOutfitLobbyVeh.insID = PERSIST.lobbyVehicleIns
                    end
                end
                PERSIST.hallThemeResID = tonumber(PERSIST.loaded and PERSIST.loaded.hallTheme)
                PERSIST.hallThemeIns = nil
                if PERSIST.hallThemeResID then
                    _G.AddOutfitLobbyTheme = _G.AddOutfitLobbyTheme or {}
                    _G.AddOutfitLobbyTheme.manual = true
                    _G.AddOutfitLobbyTheme.resID = PERSIST.hallThemeResID
                end
                PERSIST.configChassisLight = tonumber(PERSIST.loaded and PERSIST.loaded.chassisLight)
                if PERSIST.loaded and PERSIST.loaded.chassisLightMap then
                    PERSIST.configChassisLightMap = PERSIST.loaded.chassisLightMap
                end
                return
            end
        end
    end)
end

function F.persistApplyLoaded()
    local saved = PERSIST.loaded
    if not saved then return end
    PERSIST.loaded = nil
    local cch = F.cache()
    local any = false
    for _, s in ipairs(PERSIST_SLOTS) do
        local res = tonumber(saved[s[1]]) or tonumber(PERSIST.configSlots and PERSIST.configSlots[s[1]])
        if res and res > 0 and not cch[s[2]] then
            local ins = R.resToIns[res]
            if ins then
                cch[s[2]], cch[s[3]] = res, ins
                _G[s[4]] = res
                any = true
            end
        end
    end
    PERSIST.configWeapons = F.sanitizeConfigWeapons(saved.weapons or PERSIST.configWeapons)
    if saved.weapons and F.reapplyWeaponsFromConfig() then
        any = true
    end
    if saved.vehicleSlots then
        PERSIST.configVehicleSlots = saved.vehicleSlots
        if F.reapplyVehicleSlotsFromConfig(true) then
            any = true
        end
    end
    if saved.hallTheme then
        PERSIST.hallThemeResID = tonumber(saved.hallTheme)
        if PERSIST.hallThemeResID and F.reapplyHallThemeFromConfig(true) then
            any = true
        end
    end
    if saved.chassisLight then
        PERSIST.configChassisLight = tonumber(saved.chassisLight)
    end
    if saved.chassisLightMap then
        PERSIST.configChassisLightMap = saved.chassisLightMap
    end
    
    if saved.motions then
        PERSIST.configMotions = saved.motions
        DataMgr.MotionSlotList = DataMgr.MotionSlotList or {}
        for slot, res in pairs(saved.motions) do
            local ins = R.resToIns[res]
            if ins then DataMgr.MotionSlotList[slot] = ins end
        end
        if EventSystem and EVENTTYPE_MOTION and EVENTID_MOTION_UPDATE_SLOT_LIST then
            EventSystem:postEvent(EVENTTYPE_MOTION, EVENTID_MOTION_UPDATE_SLOT_LIST)
        end
    end
    if any then
        _matchApplied = false
        F.perfInvalidateLobby()
    end
end

function F.getEntity()
    local ok, dc = pcall(require, "client.slua.logic.wardrobe.logic_wardrobe_data_center")
    if not ok or not dc then return nil end
    local ok2, e = pcall(dc.GetWardrobeData)
    return ok2 and e or nil
end

function F.firstInsForRes(entity, resID)
    local arr = entity.ResIDToIndexArrayMap and entity.ResIDToIndexArrayMap[resID]
    if not arr then return nil end
    for _, idx in pairs(arr) do
        local d = entity._data[idx]
        if d and d.count and d.count > 0 then return d.insID end
    end
    return nil
end

function F.injectOne(entity, resID, insID)
    local ownedIns = F.firstInsForRes(entity, resID)
    if ownedIns then
        F.ensureInjectedItemAlive(entity, resID, ownedIns)
        R.resToIns[resID] = ownedIns
        R.insToRes[ownedIns] = resID
        F.indexWeaponSkin(resID, ownedIns)
        return true
    end
    local row = {
        instid = insID,
        res_id = resID,
        count = 1,
        lock_cnt = 0,
        isnew = 0,
        valid_hours = 0,
        expire_ts = 0,
    }
    entity:AddData(row)
    pcall(function()
        if entity.LoadConfigForData and CDataTable and CDataTable.GetTableData then
            local idx = entity._DataCount
            if idx and entity._data[idx] then
                entity:LoadConfigForData(entity._data[idx], CDataTable.GetTableData)
            end
        end
    end)
    R.insToRes[insID] = resID
    R.resToIns[resID] = insID
    F.indexWeaponSkin(resID, insID)
    return true
end

function F.reviveExpiredOwned(entity)
    entity = entity or F.getEntity()
    if not entity or not entity.bInit or not entity._data then return end
    local now = 0
    pcall(function()
        local TimeUtil = require("client.common.time_util")
        now = tonumber(TimeUtil.GetServerTimeInSec()) or 0
    end)
    if now <= 0 then return end
    _G.AddOutfitRevived = _G.AddOutfitRevived or {}
    local n = 0
    for i = 1, (entity._DataCount or #entity._data) do
        local d = entity._data[i]
        if d then
            local exp = tonumber(d.expire_ts or d.expireTS) or 0
            local res = tonumber(d.res_id or d.resID)
            local ins = tonumber(d.instid or d.insID)
            if exp > 0 and exp <= now and res and ins and (tonumber(d.count) or 0) > 0 then
                d.expire_ts = 0
                if d.expireTS ~= nil then d.expireTS = 0 end
                if d.valid_hours ~= nil then d.valid_hours = 0 end
                _G.AddOutfitRevived[res] = ins
                n = n + 1
            end
        end
    end
end

function F.mergeRevivedIntoMaps()
    for res, ins in pairs(_G.AddOutfitRevived or {}) do
        if not R.resToIns[res] then
            R.resToIns[res] = ins
            R.insToRes[ins] = res
            F.indexWeaponSkin(res, ins)
        end
    end
end

function F.injectArmory(resID, insID)
    local wid = F.weaponIdFromSkin(resID)
    if not wid then return end
    local Arm = require("client.logic.armory.logic_armory")
    Arm.rsp_list = Arm.rsp_list or { skin_list = {}, install_list = {} }
    Arm.rsp_list.skin_list = Arm.rsp_list.skin_list or {}
    Arm.rsp_list.install_list = Arm.rsp_list.install_list or {}
    if not Arm.rsp_list.skin_list[wid] then Arm.rsp_list.skin_list[wid] = {} end
    Arm.rsp_list.skin_list[wid][resID] = { is_open = 1 }
    Arm.WardrobeInsList = Arm.WardrobeInsList or {}
    Arm.WardrobeInsList[resID] = insID
end

function F.mergeInjectedArmorySkins()
    for _, skins in pairs(R.byWeapon) do
        for resID, insID in pairs(skins) do
            F.injectArmory(resID, insID)
        end
    end
end

function F.injectAll(entity)
     
    entity = entity or F.getEntity()
    if not entity or not entity.bInit then return false end
    local n, nNew = 0, 0

    local expandedItems = {}
    for _, resID in ipairs(ITEMS) do
        table.insert(expandedItems, resID)
        local resNum = tonumber(resID)
        if resNum then
            
            local isBag = (resNum >= 1501000000 and resNum <= 1501999999)
            local isHelmet = (resNum >= 1502000000 and resNum <= 1502999999) or (resNum >= 1505000000 and resNum <= 1505999999)
            
            if isBag or isHelmet then
                table.insert(expandedItems, resNum + 1000) 
                table.insert(expandedItems, resNum + 2000) 
            end
        end
    end

    for i, resID in ipairs(expandedItems) do
        local insID = INS_BASE + i
        local had = R.resToIns[resID] ~= nil
        if F.injectOne(entity, resID, insID) then
            n = n + 1
            if not had then nNew = nNew + 1 end
            local c = F.cfg(resID)
            if GUN_SUB[F.subType(c)] or F.subType(c) == MELEE_ID then
                F.injectArmory(resID, insID)
            end
        end
    end

    if not _G.AddOutfitUnexpireDone then
        _G.AddOutfitUnexpireDone = true
        pcall(F.reviveExpiredOwned, entity)
    end
    F.mergeRevivedIntoMaps()
    F.sanitizeAllInjectedExpire()
    F.ensureInjectedResources()
    return n > 0
end

function F.refreshWardrobe()
    pcall(function()
        if EventSystem and EVENTTYPE_WARDROBE then
            if EVENTID_WARDROBE_UPDATE_ITEM_LIST then
                EventSystem:postEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_ITEM_LIST)
            end
            if EVENTID_WARDROBE_UPDATE_AVATAR_LIST then
                EventSystem:postEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_AVATAR_LIST)
            end
            if EVENTID_WARDROBE_UPDATE_GUN_LIST then
                EventSystem:postEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_GUN_LIST, -1)
            end
        end
    end)
end

function F.refreshWardrobeOnce()
    if LOBBY.wardrobeRefreshed then return end
    LOBBY.wardrobeRefreshed = true
    F.refreshWardrobe()
end

function F.scheduleInjectRefresh()
    LOBBY.injectRefreshGen = (LOBBY.injectRefreshGen or 0) + 1
    local gen = LOBBY.injectRefreshGen
    F.later(0.4, function()
        if gen ~= LOBBY.injectRefreshGen then return end
        F.refreshWardrobe()
    end)
end

function F.putOnOutfit(insID)
    insID = tonumber(insID)
    local resID = R.insToRes[insID]
    if not resID then
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local d0 = wd:GetValidHallDepotItemDataByInsID(insID) or wd:GetHallDepotItemDataByInsID(insID)
        resID = d0 and tonumber(d0.resID or d0.res_id)
    end
    if not resID or resID <= 0 then return end
    if not R.insToRes[insID] then R.insToRes[insID] = resID; R.resToIns[resID] = insID end
    F.ensureDepotItemValid(insID, resID)
    if not F.isResourcesReady(resID) then
        F.requestResourceDownload(resID)
        return
    end
    if not F.isSuitRes(resID) then
        if F.isTshirtRes(resID) then return F.putOnRoleWear(insID) end
        return
    end
    local wd = require("client.slua.logic.wardrobe.wardrobe_data")
    local d = wd:GetHallDepotItemDataByInsID(insID)
    if not d then return end

    local suitFilter = function(r) return F.isSuitRes(r) end
    local oldIns, oldRes = F.findWornInsBySubType(OUTFIT_SUB, suitFilter)
    F.removeRoleWearBySubType(OUTFIT_SUB, suitFilter)
    F.saveEquip(resID, insID)

    local slot = PKG_SLOT
    pcall(function()
        local wfu = require("client.slua.logic.wardrobe.fashionbag.wardrobe_fashion_utils")
        local idx = wfu.GetRoleWearIndexBySubType and wfu:GetRoleWearIndexBySubType(OUTFIT_SUB)
        if idx then slot = idx end
    end)

    local olditem
    if oldIns and oldIns ~= insID then
        olditem = { res_id = oldRes or R.insToRes[oldIns], count = 1, instid = oldIns }
    end

    local WRH = require("client.network.Protocol.WardRobeHandler")
    local item = { res_id = resID, count = 1, instid = insID }
    WRH.on_depot_put_on_rsp(NET_OK, item, olditem, slot, insID, oldIns or 0)

    pcall(function()
        local av = require("client.slua.logic.wardrobe.logic_wardrobe_avatar")
        av:AddToWearInfo(OUTFIT_SUB, insID, resID, 0, 0)
        F.syncFashionBagRolewear()
    end)
end

function F.putOnHat(insID)
    insID = tonumber(insID)
    local resID = R.insToRes[insID]
    if not resID then
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local d0 = wd:GetValidHallDepotItemDataByInsID(insID) or wd:GetHallDepotItemDataByInsID(insID)
        resID = d0 and tonumber(d0.resID or d0.res_id)
    end
    if not resID or resID <= 0 then return end
    if not R.insToRes[insID] then R.insToRes[insID] = resID; R.resToIns[resID] = insID end
    F.ensureDepotItemValid(insID, resID)
    if not F.isResourcesReady(resID) then
        F.requestResourceDownload(resID)
        return
    end
    local wd = require("client.slua.logic.wardrobe.wardrobe_data")
    local d = wd:GetHallDepotItemDataByInsID(insID)
    if not d then return end
    local st = F.subType(F.cfg(resID)) or HAT_SUB

    local oldIns, oldRes = F.findWornInsBySubType(st)
    if not oldIns and st ~= HAT_SUB then
        oldIns, oldRes = F.findWornInsBySubType(HAT_SUB)
    end
    F.removeRoleWearBySubType(st)
    if st ~= HAT_SUB then F.removeRoleWearBySubType(HAT_SUB) end
    F.saveEquip(resID, insID)

    local slot = 1
    pcall(function()
        local wfu = require("client.slua.logic.wardrobe.fashionbag.wardrobe_fashion_utils")
        local idx = wfu.GetRoleWearIndexBySubType and wfu:GetRoleWearIndexBySubType(st)
        if idx then slot = idx end
    end)

    local olditem
    if oldIns and oldIns ~= insID then
        olditem = { res_id = oldRes or R.insToRes[oldIns], count = 1, instid = oldIns }
    end

    local WRH = require("client.network.Protocol.WardRobeHandler")
    local item = { res_id = resID, count = 1, instid = insID, color = d.color, pattern = d.pattern }
    WRH.on_depot_put_on_rsp(NET_OK, item, olditem, slot, insID, oldIns or 0)

    pcall(function()
        local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
        fbd:SetHeadShow(insID)
        F.syncFashionBagRolewear()
    end)
    F.invalidateSocialWearCache()
end

function F.putOnFaceAccessory(insID)
    insID = tonumber(insID)
    local resID = R.insToRes[insID]
    if not resID then
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local d0 = wd:GetValidHallDepotItemDataByInsID(insID) or wd:GetHallDepotItemDataByInsID(insID)
        resID = d0 and tonumber(d0.resID or d0.res_id)
    end
    if not resID or resID <= 0 then return end
    if not R.insToRes[insID] then R.insToRes[insID] = resID; R.resToIns[resID] = insID end
    F.ensureDepotItemValid(insID, resID)
    if not F.isResourcesReady(resID) then
        F.requestResourceDownload(resID)
        return
    end
    local wd = require("client.slua.logic.wardrobe.wardrobe_data")
    local d = wd:GetHallDepotItemDataByInsID(insID)
    if not d then return end
    local st = F.subType(F.cfg(resID)) or tonumber(d.itemSubType)
    if not FACE_SUBS[st] then return end

    local oldIns, oldRes = F.findWornInsBySubType(st)
    F.removeRoleWearBySubType(st)
    F.saveEquip(resID, insID)

    local slot = (st == MASK_SUB) and 2 or 6
    pcall(function()
        local wfu = require("client.slua.logic.wardrobe.fashionbag.wardrobe_fashion_utils")
        local idx = wfu.GetRoleWearIndexBySubType and wfu:GetRoleWearIndexBySubType(st)
        if idx then slot = idx end
    end)

    local olditem
    if oldIns and oldIns ~= insID then
        olditem = { res_id = oldRes or R.insToRes[oldIns], count = 1, instid = oldIns }
    end

    local WRH = require("client.network.Protocol.WardRobeHandler")
    local item = { res_id = resID, count = 1, instid = insID, color = d.color, pattern = d.pattern }
    WRH.on_depot_put_on_rsp(NET_OK, item, olditem, slot, insID, oldIns or 0)

    pcall(function() F.syncFashionBagRolewear() end)
    F.invalidateSocialWearCache()
end

function F.canRoleWear(resID, st)
    st = st or F.subType(F.cfg(resID))
    if FACE_SUBS[st] or BODY_SUBS[st] then return true end
    if st == GLOVES_SUB then return true end
    if st == OUTFIT_SUB and F.wardrobeTab(resID) == TAB_CLOTHES then return true end
    return false
end

F.putOnRoleWear = function(insID)
    insID = tonumber(insID)
    local resID = R.insToRes[insID]
    if not resID then
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local d0 = wd:GetValidHallDepotItemDataByInsID(insID) or wd:GetHallDepotItemDataByInsID(insID)
        resID = d0 and tonumber(d0.resID or d0.res_id)
    end
    if not resID or resID <= 0 then return end
    if not R.insToRes[insID] then R.insToRes[insID] = resID; R.resToIns[resID] = insID end
    F.ensureDepotItemValid(insID, resID)
    if not F.isResourcesReady(resID) then
        F.requestResourceDownload(resID)
        return
    end
    local wd = require("client.slua.logic.wardrobe.wardrobe_data")
    local d = wd:GetHallDepotItemDataByInsID(insID)
    if not d then return end
    local st = F.subType(F.cfg(resID)) or tonumber(d.itemSubType)
    if not F.canRoleWear(resID, st) then return end

    local filterFn
    if st == OUTFIT_SUB then
        filterFn = function(r) return F.wardrobeTab(r) == TAB_CLOTHES end
    end
    local oldIns, oldRes = F.findWornInsBySubType(st, filterFn)
    F.removeRoleWearBySubType(st, filterFn)
    F.saveEquip(resID, insID)

    local slot = PKG_SLOT
    pcall(function()
        local wfu = require("client.slua.logic.wardrobe.fashionbag.wardrobe_fashion_utils")
        local idx = wfu.GetRoleWearIndexBySubType and wfu:GetRoleWearIndexBySubType(st)
        if idx then slot = idx end
    end)

    local olditem
    if oldIns and oldIns ~= insID then
        olditem = { res_id = oldRes or R.insToRes[oldIns], count = 1, instid = oldIns }
    end

    local WRH = require("client.network.Protocol.WardRobeHandler")
    local item = { res_id = resID, count = 1, instid = insID, color = d.color, pattern = d.pattern }
    WRH.on_depot_put_on_rsp(NET_OK, item, olditem, slot, insID, oldIns or 0)

    if BAG_SUBS[st] or HELMET_SUBS[st] then
        pcall(function()
            DataMgr.equipmentSkinInsIDTable = DataMgr.equipmentSkinInsIDTable or {}
            DataMgr.equipmentSkinInsIDTable[st] = insID
            local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
            local bag = fbd.GetCurrentFashionBag and fbd:GetCurrentFashionBag()
            if bag then
                if st == 504 or st == 501 then
                    DataMgr.equipmentSkinInsIDTable[504] = insID
                    bag.bag_skin = insID
                    
                    local HT = require("client.logic.lobby.hall_theme_utils")
                    if HT and HT.PutOnBag then HT.PutOnBag(fbd:GetFashionBagUseIndex()) end
                elseif st == 505 or st == 502 then
                    DataMgr.equipmentSkinInsIDTable[505] = insID
                    bag.helmet_skin = insID
                    
                    fbd:SetHeadShow(insID)
                    local WRH = require("client.network.Protocol.WardRobeHandler")
                    if WRH and WRH.send_depot_set_head_show_req then 
                        WRH.send_depot_set_head_show_req(insID) 
                    end
                end
            end

            local lav = require("client.slua.logic.wardrobe.logic_wardrobe_avatar")
            if lav and lav.AvatarChange then
                lav:AvatarChange(resID, true, 0, 0)
            end
        end)
    end

    pcall(function() F.syncFashionBagRolewear() end)
    F.invalidateSocialWearCache()
end

function F.putOnGloves(insID)
    insID = tonumber(insID)
    local resID = R.insToRes[insID]
    if not resID then
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local d0 = wd:GetValidHallDepotItemDataByInsID(insID) or wd:GetHallDepotItemDataByInsID(insID)
        resID = d0 and tonumber(d0.resID or d0.res_id)
    end
    if not resID or resID <= 0 then return end
    if not R.insToRes[insID] then R.insToRes[insID] = resID; R.resToIns[resID] = insID end
    F.ensureDepotItemValid(insID, resID)
    if not F.isResourcesReady(resID) then
        F.requestResourceDownload(resID)
        return
    end
    local wd = require("client.slua.logic.wardrobe.wardrobe_data")
    local d = wd:GetHallDepotItemDataByInsID(insID)
    if not d then return end

    local oldIns, oldRes = F.findWornInsBySubType(GLOVES_SUB)
    F.removeRoleWearBySubType(GLOVES_SUB)
    F.saveEquip(resID, insID)

    local slot = 8
    pcall(function()
        local wfu = require("client.slua.logic.wardrobe.fashionbag.wardrobe_fashion_utils")
        local idx = wfu.GetRoleWearIndexBySubType and wfu:GetRoleWearIndexBySubType(GLOVES_SUB)
        if idx then slot = idx end
    end)

    local olditem
    if oldIns and oldIns ~= insID then
        olditem = { res_id = oldRes or R.insToRes[oldIns], count = 1, instid = oldIns }
    end

    local WRH = require("client.network.Protocol.WardRobeHandler")
    local item = { res_id = resID, count = 1, instid = insID, color = d.color, pattern = d.pattern, expire_ts = 0 }
    WRH.on_depot_put_on_rsp(NET_OK, item, olditem, slot, insID, oldIns or 0)

    pcall(function()
        local logic_wardrobe_avatar = require("client.slua.logic.wardrobe.logic_wardrobe_avatar")
        logic_wardrobe_avatar:AddToWearInfo(GLOVES_SUB, insID, resID, d.color or 0, d.pattern or 0)
        DataMgr.UpdateRoleWearData(insID, oldIns or 0)
        logic_wardrobe_avatar:AvatarChange(resID, true, d.color, d.pattern)
    end)
    pcall(function()
        local wl = require("client.slua.logic.wardrobe.logic_wardrobe_new")
        if wl.SetClickItemInsId then wl:SetClickItemInsId(insID) end
    end)
    pcall(function()
        if EventSystem and EVENTTYPE_WARDROBE then
            if EVENTID_WARDROBE_UPDATE_ITEM_LIST then
                EventSystem:postEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_ITEM_LIST)
            end
            if EVENTID_WARDROBE_UPDATE_AVATAR_LIST then
                EventSystem:postEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_AVATAR_LIST)
            end
        end
    end)
    F.invalidateSocialWearCache()
end

function F.ensureDepotItemValid(insID, resID)
    insID = tonumber(insID)
    if not insID then return end
    pcall(function()
        local entity = F.getEntity()
        if entity and entity.GetDataByInsID then
            local d = entity:GetDataByInsID(insID)
            if d then
                d.expire_ts = 0
                if d.expireTS ~= nil then d.expireTS = 0 end
                if d.valid_hours ~= nil then d.valid_hours = 0 end
            end
        end
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local hd = wd:GetHallDepotItemDataByInsID(insID)
        if hd then
            hd.expire_ts = 0
            if hd.expireTS ~= nil then hd.expireTS = 0 end
            if hd.valid_hours ~= nil then hd.valid_hours = 0 end
        end
    end)
end

function F.clearItemExpire(itemData, insID, resID)
    F.ensureDepotItemValid(insID, resID)
    if type(itemData) == "table" then
        itemData.expireTS = 0
        itemData.expire_ts = 0
        itemData.expireTs = 0
    end
end

function F.onGlideClick(self, itemData)
    if not itemData then return end
    local insID = tonumber(itemData.ins_id)
    local resID = tonumber(itemData.res_id)
    F.clearItemExpire(itemData, insID, resID)
    local isGlide = resID and F.isGlideRes(resID)
    if not isGlide and itemData.itemSubType then
        isGlide = GLIDER_SUBS[tonumber(itemData.itemSubType)] == true
    end
    if insID and resID and isGlide then
        F.saveEquip(resID, insID)
        if F.putOnGlider(insID) then
            pcall(function()
                if self.ShowGlide then self:ShowGlide(resID) end
                if self.ChangeItemStatus then self:ChangeItemStatus(insID, true) end
            end)
            return
        end
    end
    if _G.AddOutfitGlideClickOrig then
        F.clearItemExpire(itemData, insID, resID)
        return _G.AddOutfitGlideClickOrig(self, itemData)
    end
end

function F.onParachuteClick(self, itemData)
    if not itemData then return end
    local insID = tonumber(itemData.ins_id)
    local resID = tonumber(itemData.res_id)
    F.clearItemExpire(itemData, insID, resID)
    if insID and resID and F.isParachuteRes(resID) then
        F.saveEquip(resID, insID)
        if F.putOnParachute(insID) then
            pcall(function()
                if self.ChangeItemStatus then self:ChangeItemStatus(insID, true) end
            end)
            return
        end
    end
    if _G.AddOutfitParaClickOrig then
        return _G.AddOutfitParaClickOrig(self, itemData)
    end
end

function F.hookAirborneClick()
    pcall(function()
        local WG = require("client.slua.umg.Wardrobe.subtab_gliding")
        if WG then
            if not WG._AddOutfitGlideWrapped then
                WG._AddOutfitGlideWrapped = true
                _G.AddOutfitGlideClickOrig = WG.ClickItem
            end
            WG.ClickItem = function(self, itemData)
                return F.onGlideClick(self, itemData)
            end
        end
        local WP = require("client.slua.umg.Wardrobe.subtab_parachute")
        if WP then
            if not WP._AddOutfitParaWrapped then
                WP._AddOutfitParaWrapped = true
                _G.AddOutfitParaClickOrig = WP.ClickItem
            end
            WP.ClickItem = function(self, itemData)
                return F.onParachuteClick(self, itemData)
            end
        end
    end)
    pcall(function()
        local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
        if fbd and not fbd._AddOutfitAirborneFBHooked then
            fbd._AddOutfitAirborneFBHooked = true
            local oG = fbd.UpdateAircraftOrGliding
            fbd.UpdateAircraftOrGliding = function(self, putOnID, bAircraft)
                local r = oG(self, putOnID, bAircraft)
                local ins = tonumber(putOnID)
                if ins and ins > 0 then
                    local wd = require("client.slua.logic.wardrobe.wardrobe_data")
                    local d = wd:GetValidHallDepotItemDataByInsID(ins) or wd:GetHallDepotItemDataByInsID(ins)
                    local res = d and tonumber(d.resID)
                    if res and F.isGlideRes(res) then F.saveEquip(res, ins) end
                end
                return r
            end
            local oP = fbd.UpdateParachute
            if oP then
                fbd.UpdateParachute = function(self, insID)
                    local r = oP(self, insID)
                    local ins = tonumber(insID)
                    if ins and ins > 0 then
                        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
                        local d = wd:GetValidHallDepotItemDataByInsID(ins) or wd:GetHallDepotItemDataByInsID(ins)
                        local res = d and tonumber(d.resID)
                        if res and F.isParachuteRes(res) then F.saveEquip(res, ins) end
                    end
                    return r
                end
            end
        end
    end)
    pcall(function()
        if not ModuleManager or not ModuleManager.GetModule then return end
        local FB = ModuleManager.GetModule(ModuleManager.LobbyModuleConfig.FashionBagEditUtils)
        if FB and not FB._AddOutfitFBBagHooked then
            FB._AddOutfitFBBagHooked = true
            local o = FB.PutOnFashionBagItem
            FB.PutOnFashionBagItem = function(self, itemData)
                if itemData then
                    F.clearItemExpire(itemData, itemData.ins_id, itemData.res_id)
                end
                local r = o(self, itemData)
                if itemData then
                    local res = tonumber(itemData.res_id)
                    local ins = tonumber(itemData.ins_id)
                    if res and ins and (F.isGlideRes(res) or F.isParachuteRes(res)) then
                        F.saveEquip(res, ins)
                    end
                end
                return r
            end
        end
    end)
end

function F.putOnParachute(insID)
    insID = tonumber(insID)
    local resID = R.insToRes[insID]
    if not resID then
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local d = wd:GetValidHallDepotItemDataByInsID(insID) or wd:GetHallDepotItemDataByInsID(insID)
        resID = d and tonumber(d.resID)
    end
    if not resID or not F.isParachuteRes(resID) then return false end
    if not R.insToRes[insID] then R.insToRes[insID] = resID end
    F.ensureDepotItemValid(insID, resID)
    F.saveEquip(resID, insID)
    F.ensureInjectedItemAlive(nil, resID, insID)
    local ready = F.isResourcesReady(resID)
    if not ready then F.requestResourceDownload(resID) end
    pcall(function()
        local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
        if fbd.SetParachute then fbd:SetParachute(insID) end
        if fbd.UpdateParachute then fbd:UpdateParachute(insID) end
    end)
    if ready then
        local item = {
            res_id = resID, resID = resID,
            instid = insID, ins_id = insID, insID = insID,
            expire_ts = 0, expireTS = 0, count = 1,
        }
        local WRH = require("client.network.Protocol.WardRobeHandler")
        WRH.on_depot_put_on_rsp(NET_OK, item, nil, 1, insID, 0)
    end
    return true
end

function F.putOnGlider(insID)
    insID = tonumber(insID)
    local resID = R.insToRes[insID]
    if not resID then
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local d = wd:GetValidHallDepotItemDataByInsID(insID) or wd:GetHallDepotItemDataByInsID(insID)
        resID = d and tonumber(d.resID)
    end
    if not resID or resID <= 0 then return false end
    local st = F.depotSubType(insID, resID)
    if not F.isGlideRes(resID) and not GLIDER_SUBS[st] then return false end
    if not R.insToRes[insID] then R.insToRes[insID] = resID end
    F.ensureDepotItemValid(insID, resID)
    F.saveEquip(resID, insID)
    F.ensureInjectedItemAlive(nil, resID, insID)
    local ready = F.isResourcesReady(resID)
    if not ready then F.requestResourceDownload(resID) end
    local bAircraft = false
    pcall(function()
        local ModelDisplayTypeHelper = require("client.logic.avatar.ModelDisplayTypeHelper")
        local st = F.subType(F.cfg(resID))
        bAircraft = ModelDisplayTypeHelper.IsGlideSmoke(st)
    end)
    pcall(function()
        local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
        if fbd.UpdateAircraftOrGliding then
            fbd:UpdateAircraftOrGliding(insID, bAircraft)
        elseif fbd.SetGliding then
            fbd:SetGliding(insID)
            if DataMgr.UpdateEffect then DataMgr.UpdateEffect(insID) end
        end
    end)
    if ready then
        local item = {
            res_id = resID, resID = resID,
            instid = insID, ins_id = insID, insID = insID,
            expire_ts = 0, expireTS = 0, count = 1,
        }
        local WRH = require("client.network.Protocol.WardRobeHandler")
        WRH.on_depot_put_on_rsp(NET_OK, item, nil, 1, insID, 0)
    end
    return true
end

function F.syncAirborneToDataMgr()
    F.applyPersistSlotsToCache()
    local cch = F.cache()
    local paraRes = F.getDesiredParachuteRes()
    local gliderRes = F.getDesiredGliderRes()
    if paraRes and paraRes > 0 and not cch.parachuteIns then
        cch.parachuteIns = F.resolveInsForRes(paraRes)
        cch.parachuteRes = paraRes
    end
    if gliderRes and gliderRes > 0 and not cch.gliderIns then
        cch.gliderIns = F.resolveInsForRes(gliderRes)
        cch.gliderRes = gliderRes
    end
    pcall(function()
        local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
        if cch.parachuteIns and tonumber(cch.parachuteIns) > 0 then
            if fbd.SetParachute then fbd:SetParachute(cch.parachuteIns) end
            if DataMgr.roleData then DataMgr.roleData.parachute = tostring(cch.parachuteIns) end
        end
        if cch.gliderIns and tonumber(cch.gliderIns) > 0 then
            local bAircraft = false
            if cch.gliderRes then
                pcall(function()
                    local MDH = require("client.logic.avatar.ModelDisplayTypeHelper")
                    bAircraft = not MDH.IsGlideSmoke(F.subType(F.cfg(cch.gliderRes)))
                end)
            end
            if fbd.UpdateAircraftOrGliding then
                fbd:UpdateAircraftOrGliding(cch.gliderIns, bAircraft)
            elseif fbd.SetGliding then
                fbd:SetGliding(cch.gliderIns)
                if DataMgr.UpdateEffect then DataMgr.UpdateEffect(cch.gliderIns) end
            end
            if DataMgr.roleData then
                if bAircraft then
                    DataMgr.roleData.aircraft_put_id = tostring(cch.gliderIns)
                    DataMgr.gliding = cch.gliderIns
                else
                    DataMgr.roleData.gliding = tostring(cch.gliderIns)
                end
            end
        end
    end)
end

function F.putOnGenericInjected(insID)
    insID = tonumber(insID)
    local resID = R.insToRes[insID]
    if not resID then return end
    if not F.isResourcesReady(resID) then
        F.requestResourceDownload(resID)
        return
    end
    F.saveEquip(resID, insID)
    local WRH = require("client.network.Protocol.WardRobeHandler")
    WRH.on_depot_put_on_rsp(NET_OK, { res_id = resID, count = 1, instid = insID }, nil, 1, insID, 0)
end

function F.clearEquipCache(resID)
    local st = F.subType(F.cfg(resID))
    local cch = F.cache()
    if st == OUTFIT_SUB then
        if F.wardrobeTab(resID) == TAB_CLOTHES then
            cch.tshirtRes, cch.tshirtIns = nil, nil
            _G.AddOutfitLastLobbyTshirtRes = nil
            F.persistForgetSlot("tshirt")
        else
            cch.outfitRes, cch.outfitIns = nil, nil
            _G.AddOutfitLastLobbyOutfitRes = nil
            F.persistForgetSlot("outfit")
        end
    elseif st == HAT_SUB or HEAD_SUBS[st] then
        cch.hatRes, cch.hatIns = nil, nil
        _G.AddOutfitLastLobbyHatRes = nil
        F.persistForgetSlot("hat")
    elseif st == MASK_SUB then
        cch.maskRes, cch.maskIns = nil, nil
        _G.AddOutfitLastLobbyMaskRes = nil
        F.persistForgetSlot("mask")
    elseif st == GLASS_SUB then
        cch.glassRes, cch.glassIns = nil, nil
        _G.AddOutfitLastLobbyGlassRes = nil
        F.persistForgetSlot("glass")
    elseif st == PANTS_SUB then
        cch.pantsRes, cch.pantsIns = nil, nil
        _G.AddOutfitLastLobbyPantsRes = nil
        F.persistForgetSlot("pants")
    elseif st == SHOES_SUB then
        cch.shoesRes, cch.shoesIns = nil, nil
        _G.AddOutfitLastLobbyShoesRes = nil
        F.persistForgetSlot("shoes")
    elseif BAG_SUBS[st] then
        cch.bagRes, cch.bagIns = nil, nil
        _G.AddOutfitLastLobbyBagRes = nil
        F.persistForgetSlot("bag")
    elseif HELMET_SUBS[st] then
        cch.helmetRes, cch.helmetIns = nil, nil
        _G.AddOutfitLastLobbyHelmetRes = nil
        F.persistForgetSlot("helmet")
    elseif st == PARACHUTE_SUB then
        cch.parachuteRes, cch.parachuteIns = nil, nil
        _G.AddOutfitLastLobbyParachuteRes = nil
        F.persistForgetSlot("parachute")
    elseif F.isGlideRes(resID) then
        cch.gliderRes, cch.gliderIns = nil, nil
        _G.AddOutfitLastLobbyGliderRes = nil
        F.persistForgetSlot("glider")
    elseif st == GLOVES_SUB then
        cch.glovesRes, cch.glovesIns = nil, nil
        _G.AddOutfitLastLobbyGlovesRes = nil
        F.persistForgetSlot("gloves")
    end
    _matchApplied = false
    F.invalidateSocialWearCache()
    F.perfInvalidateLobby()
    F.persistMarkDirty()
end

function F.takeOffInjected(insID)
    insID = tonumber(insID)
    local resID = R.insToRes[insID]
    if not resID then return end
    local st = F.subType(F.cfg(resID))

    pcall(function()
        local WRH = require("client.network.Protocol.WardRobeHandler")
        WRH.on_depot_put_down_rsp(NET_OK, { res_id = resID, count = 1 }, insID)
    end)

    pcall(function()
        local AvatarData = require("client.logic.data.AvatarData")
        AvatarData.RemoveRoleWearDataByValue(insID)
    end)
    if st == HAT_SUB or HEAD_SUBS[st] then
        pcall(function()
            local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
            local bag = fbd.GetCurrentFashionBag and fbd:GetCurrentFashionBag()
            if bag and tonumber(bag.head_show) == insID then fbd:SetHeadShow(0) end
        end)
    end
    if BAG_SUBS[st] or HELMET_SUBS[st] then
        pcall(function()
            local t = DataMgr.equipmentSkinInsIDTable
            if t then
                for _, k in ipairs({ st, 504, 505 }) do
                    if tonumber(t[k]) == insID then t[k] = 0 end
                end
            end
            local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
            local bag = fbd.GetCurrentFashionBag and fbd:GetCurrentFashionBag()
            if bag then
                if tonumber(bag.bag_skin) == insID then bag.bag_skin = 0 end
                if tonumber(bag.helmet_skin) == insID then bag.helmet_skin = 0 end
            end
        end)
    end

    F.clearEquipCache(resID)
    pcall(function() F.syncFashionBagRolewear() end)
end

function F.syncWeaponArmorySilent(weaponID, insID)
    weaponID, insID = tonumber(weaponID), tonumber(insID)
    if not weaponID or not insID or not F.isInjectedIns(insID) then return end
    local resID = R.insToRes[insID]
    if not resID then return end
    local Arm = require("client.logic.armory.logic_armory")
    Arm.rsp_list = Arm.rsp_list or { skin_list = {}, install_list = {} }
    Arm.rsp_list.install_list = Arm.rsp_list.install_list or {}
    F.injectArmory(resID, insID)
    Arm.rsp_list.install_list[weaponID] = { skin_id = insID }
    pcall(function()
        local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
        if fbd.UpdateCurrentFashionBagWeaponSkin then
            fbd:UpdateCurrentFashionBagWeaponSkin(weaponID, insID)
        end
    end)
end

function F.equipWeaponSkin(weaponID, insID, forceVisual)
    weaponID, insID = tonumber(weaponID), tonumber(insID)
    if not weaponID or not insID or not F.isInjectedIns(insID) then return false end
    local resID = R.insToRes[insID]
    if not resID then return false end

    _G.AddOutfitWeaponEquipped = _G.AddOutfitWeaponEquipped or {}
    if not forceVisual and F.isWeaponVisuallyEquipped(weaponID, insID) then
        F.syncWeaponArmorySilent(weaponID, insID)
        return false
    end
    F.saveEquip(resID, insID)

    local Arm = require("client.logic.armory.logic_armory")
    local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
    local HT = require("client.logic.lobby.hall_theme_utils")
    local wgl = require("client.slua.logic.wardrobe.logic_wardrobe_gun")

    F.injectArmory(resID, insID)
    Arm.rsp_list.install_list[weaponID] = { skin_id = insID }
    if fbd.UpdateCurrentFashionBagWeaponSkin then
        fbd:UpdateCurrentFashionBagWeaponSkin(weaponID, insID)
    end

    local bagIdx = fbd:GetFashionBagUseIndex()
    HT.proc_skin_list_chg("weapon_skin", weaponID, insID, bagIdx, {})

    wgl:SetGunID(weaponID)
    wgl:UpdateCurrentGunAvatar(weaponID, insID)

    if EventSystem and EVENTTYPE_ARMORY and EVENTID_ARMORY_EQUIP_STAT_CHANGE then
        EventSystem:postEvent(EVENTTYPE_ARMORY, EVENTID_ARMORY_EQUIP_STAT_CHANGE, resID)
    end
    if EventSystem and EVENTTYPE_WARDROBE and EVENTID_WARDROBE_UPDATE_CURRENT_PUT_ON_GUN then
        EventSystem:postEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_CURRENT_PUT_ON_GUN, resID)
    end
    _G.AddOutfitWeaponEquipped[weaponID] = insID
    return true
end

local SOCIAL = _G.AddOutfitSocialState or {}
_G.AddOutfitSocialState = SOCIAL
SOCIAL.debGen = SOCIAL.debGen or 0
SOCIAL.wearPatchKey = SOCIAL.wearPatchKey or nil
SOCIAL.snapshotKey = SOCIAL.snapshotKey or nil
SOCIAL.fullSnapshot = SOCIAL.fullSnapshot or nil

function F.socialDebounce(sec, fn)
    SOCIAL.debGen = (SOCIAL.debGen or 0) + 1
    local gen = SOCIAL.debGen
    F.later(sec, function()
        if gen ~= SOCIAL.debGen then return end
        pcall(fn)
    end)
end

function F.getLobbyCurPage()
    local p = nil
    pcall(function()
        local LMC = require("client.slua.logic.lobby.Main.Lobby_Main_Control")
        if LMC.GetCurPage then p = LMC.GetCurPage() end
    end)
    return p
end

function F.isLobbyLeftPage()
    return ENUM_LobbyPageType and F.getLobbyCurPage() == ENUM_LobbyPageType.Left
end

function F.getWeaponSkinResFast()
    local cch = F.cache()
    local wid = tonumber(DataMgr.Weapon_ID) or 0
    local w = wid > 0 and cch.weapons[wid] or nil
    if w and w.resID and w.resID > 0 then return w.resID end
    for _, ww in pairs(cch.weapons) do
        if ww.resID and ww.resID > 0 then return ww.resID end
    end
    return nil
end

function F.resolveLobbyWeaponSkinRes()
    if LOBBY.skinResolved then return LOBBY.cachedSkin end
    local wid = tonumber(DataMgr.Weapon_ID) or 0
    local skin = F.getWeaponSkinResFast()
    if skin and skin > 0 then return skin end

    if wid > 0 then
        local fromMatch = F.getMatchWeaponSkin(wid)
        if fromMatch and fromMatch > 0 then return fromMatch end
    end
    if MATCH_CONFIG.weaponSkins then
        for _, s in pairs(MATCH_CONFIG.weaponSkins) do
            s = tonumber(s)
            if s and s > 0 then return s end
        end
    end

    pcall(function()
        local Arm = require("client.logic.armory.logic_armory")
        local entry = Arm.rsp_list and Arm.rsp_list.install_list
            and Arm.rsp_list.install_list[wid > 0 and wid or 101004]
        local insID = tonumber(entry and entry.skin_id) or 0
        if insID > 0 and F.isInjectedIns(insID) then
            skin = tonumber(R.insToRes[insID])
        elseif insID > 0 then
            local wd = require("client.slua.logic.wardrobe.wardrobe_data")
            local d = wd:GetHallDepotItemDataByInsID(insID)
            if d and d.resID then skin = tonumber(d.resID) end
        end
    end)
    if skin and skin > 0 then return skin end

    pcall(function()
        local wgl = require("client.slua.logic.wardrobe.logic_wardrobe_gun")
        if wgl.GetSkinIdByWeaponID and wid > 0 then
            local insID = tonumber(wgl:GetSkinIdByWeaponID(wid)) or 0
            if insID > 0 and F.isInjectedIns(insID) then
                skin = tonumber(R.insToRes[insID])
            end
        end
    end)
    LOBBY.skinResolved = true
    LOBBY.cachedSkin = (skin and skin > 0) and skin or nil
    return LOBBY.cachedSkin
end

function F.resolveLobbyOutfitRes()
    if LOBBY.outfitResolved then return LOBBY.cachedOutfit end
    local cch = F.cache()
    local outfitRes = tonumber(cch.outfitRes) or 0
    if outfitRes > 0 then
        LOBBY.outfitResolved = true
        LOBBY.cachedOutfit = outfitRes
        return outfitRes
    end
    outfitRes = tonumber(_G.AddOutfitLastLobbyOutfitRes) or 0
    if outfitRes > 0 then
        LOBBY.outfitResolved = true
        LOBBY.cachedOutfit = outfitRes
        return outfitRes
    end
    if MATCH_CONFIG.outfitRes and tonumber(MATCH_CONFIG.outfitRes) > 0 then
        LOBBY.outfitResolved = true
        LOBBY.cachedOutfit = tonumber(MATCH_CONFIG.outfitRes)
        return LOBBY.cachedOutfit
    end

    local injectedRes, anyRes
    pcall(function()
        local AvatarData = require("client.logic.data.AvatarData")
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local function resFromIns(ins)
            ins = tonumber(ins)
            if not ins or ins <= 0 then return nil end
            if F.isInjectedIns(ins) then return tonumber(R.insToRes[ins]) end
            local d = wd:GetHallDepotItemDataByInsID(ins)
            return d and tonumber(d.resID) or nil
        end
        for _, ins in pairs(AvatarData.GetRoleWear()) do
            local res = resFromIns(ins)
            if res and F.isSuitRes(res) then
                if F.isInjectedRes(res) then injectedRes = res end
                anyRes = anyRes or res
            end
        end
        local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
        local bag = fbd.GetCurrentFashionBag and fbd:GetCurrentFashionBag()
        if bag and bag.rolewear_list then
            for _, ins in pairs(bag.rolewear_list) do
                local res = resFromIns(ins)
                if res and F.isSuitRes(res) then
                    if F.isInjectedRes(res) then injectedRes = res end
                    anyRes = anyRes or res
                end
            end
        end
    end)
    if injectedRes and injectedRes > 0 then
        LOBBY.outfitResolved = true
        LOBBY.cachedOutfit = injectedRes
        return injectedRes
    end
    if anyRes and anyRes > 0 then
        LOBBY.outfitResolved = true
        LOBBY.cachedOutfit = anyRes
        return anyRes
    end
    LOBBY.outfitResolved = true
    LOBBY.cachedOutfit = nil
    return nil
end

function F.rememberLobbyOutfitRes(resID)
    resID = tonumber(resID)
    if not resID or resID <= 0 or not F.isSuitRes(resID) then return end
    _G.AddOutfitLastLobbyOutfitRes = resID
    F.invalidateLobbyResolved()
    local cch = F.cache()
    if not cch.outfitRes or cch.outfitRes <= 0 then
        cch.outfitRes = resID
        if F.isInjectedRes(resID) then cch.outfitIns = R.resToIns[resID] end
    end
end

function F.wearPatchKey()
    local outfit = F.resolveLobbyOutfitRes() or 0
    local skin = F.resolveLobbyWeaponSkinRes() or 0
    local openGun = 1
    pcall(function()
        local lds = require("client.slua.logic.wardrobe.logic_display_setting")
        if lds.data and lds.data.OpenGun ~= nil then openGun = lds.data.OpenGun and 1 or 0 end
    end)
    return outfit .. "_" .. skin .. "_" .. openGun
end

function F.syncDepotShowWeaponFlags(depot)
    depot = depot or {}
    pcall(function()
        local lds = require("client.slua.logic.wardrobe.logic_display_setting")
        if lds.data then
            if lds.data.OpenGun ~= nil then depot.weapon = lds.data.OpenGun end
            if lds.data.OpenSocialWeapon ~= nil then depot.social_weapon = lds.data.OpenSocialWeapon end
        end
    end)
    return depot
end

function F.applyInjectedPspace(roleData)
    if not roleData then return end
    roleData.bshow = true
    roleData.pspace_wear_ext = roleData.pspace_wear_ext or {}
    local outfitRes = F.resolveLobbyOutfitRes()
    if outfitRes and outfitRes > 0 then
        roleData.pspace_wear_ext[ENUM_AVATAR_SHOW_TYPE.SHOW_POS_CLOTH] = { outfitRes, 0, 0 }
    end
    local skinRes = F.resolveLobbyWeaponSkinRes()
    if skinRes and skinRes > 0 then
        roleData.pspace_wear_ext[ENUM_AVATAR_SHOW_TYPE.SHOW_POS_WEAPON] = { 0, 0, 0 }
        roleData.pspace_wear_ext[ENUM_AVATAR_SHOW_TYPE.SHOW_POS_WEAPONSKIN] = { skinRes, 0, 0 }
        roleData.depot_show_info = roleData.depot_show_info or {}
        if roleData.depot_show_info.weapon == nil then
            roleData.depot_show_info.weapon = true
        end
    end
    roleData.depot_show_info = F.syncDepotShowWeaponFlags(roleData.depot_show_info)
end

function F.patchSelfWearCache(force)
    local key = F.wearPatchKey()
    if not force and SOCIAL.wearPatchKey == key then return false end
    SOCIAL.wearPatchKey = key
    SOCIAL.snapshotKey = nil
    SOCIAL.fullSnapshot = nil

    local myUid = tonumber(DataMgr.roleData.uid)
    if not myUid then return false end

    local changed = false
    pcall(function()
        local BD = ModuleManager.GetModule(ModuleManager.DataModuleConfig.BasicDataAvatarWearInfo)
        local d = BD:GetCacheData(myUid)
        if not d then
            BD:OnHandleMsgDataAndCallback(myUid, F.buildLocalRoleDataForCoupleAvatar())
            return true
        end
        local oldCloth = d.pspace_wear_ext and d.pspace_wear_ext[ENUM_AVATAR_SHOW_TYPE.SHOW_POS_CLOTH]
        local oldSkin = d.pspace_wear_ext and d.pspace_wear_ext[ENUM_AVATAR_SHOW_TYPE.SHOW_POS_WEAPONSKIN]
        F.applyInjectedPspace(d)
        local nc = d.pspace_wear_ext[ENUM_AVATAR_SHOW_TYPE.SHOW_POS_CLOTH]
        local ns = d.pspace_wear_ext[ENUM_AVATAR_SHOW_TYPE.SHOW_POS_WEAPONSKIN]
        if oldCloth ~= nc or oldSkin ~= ns or not d.bshow then changed = true end
    end)
    return force or changed
end

function F.requestSocialAvatarRefresh()
    pcall(function()
        if EventSystem and EVENTTYPE_LOBBY_SOCIAL and EVENTID_SOCIAL_LOBBY_REFRESH_AVATAR then
            EventSystem:postEvent(EVENTTYPE_LOBBY_SOCIAL, EVENTID_SOCIAL_LOBBY_REFRESH_AVATAR)
        end
    end)
end

function F.onSocialWearDirty(forceRefresh)
    SOCIAL.lastHandSkin = nil
    if F.patchSelfWearCache(forceRefresh) then
        F.requestSocialAvatarRefresh()
    end
end

function F.buildLocalRoleDataForCoupleAvatar()
    local key = F.wearPatchKey()
    if SOCIAL.fullSnapshot and SOCIAL.snapshotKey == key then
        return SOCIAL.fullSnapshot
    end
    F.syncWeaponCacheFromLobby()
    local cch = F.cache()
    local ad = DataMgr.avatarData or {}
    local gender = tonumber(ad.gamegender) or 2
    if gender < 1 then gender = 2 end

    local data = {
        uid = DataMgr.roleData.uid,
        gender = gender,
        bshow = true,
        pspace_wear_ext = {
            [ENUM_AVATAR_SHOW_TYPE.SHOW_POS_HEAD] = { tonumber(ad.headid) or 401993, 0, 0 },
            [ENUM_AVATAR_SHOW_TYPE.SHOW_POS_HAIR] = { tonumber(ad.hairid) or 40601001, 0, 0 },
            [ENUM_AVATAR_SHOW_TYPE.SHOW_POS_WEAPON] = { 0, 0, 0 },
            [ENUM_AVATAR_SHOW_TYPE.SHOW_POS_WEAPONSKIN] = { 0, 0, 0 },
        },
        depot_show_info = {
            weapon = true, social_weapon = true, idle = true,
            helmet = true, bag = true, vehicle = true, hand = true,
        },
    }

    local outfitRes = F.resolveLobbyOutfitRes()
    if outfitRes and outfitRes > 0 then
        data.pspace_wear_ext[ENUM_AVATAR_SHOW_TYPE.SHOW_POS_CLOTH] = { outfitRes, 0, 0 }
    end

    local skinRes = F.resolveLobbyWeaponSkinRes()
    if skinRes and skinRes > 0 then
        data.pspace_wear_ext[ENUM_AVATAR_SHOW_TYPE.SHOW_POS_WEAPON][1] = 0
        data.pspace_wear_ext[ENUM_AVATAR_SHOW_TYPE.SHOW_POS_WEAPONSKIN][1] = skinRes
    end
    data.depot_show_info = F.syncDepotShowWeaponFlags(data.depot_show_info)
    SOCIAL.fullSnapshot = data
    SOCIAL.snapshotKey = F.wearPatchKey()
    return data
end

local _myUidCached
function F.isMyWearData(wearData)
    if not wearData then return false end
    if not _myUidCached then
        pcall(function() _myUidCached = tonumber(DataMgr.roleData.uid) end)
    end
    return _myUidCached and tonumber(wearData.uid) == _myUidCached
end

function F.mergeInjectedWeaponIntoWearData(wearData)
    if not F.isMyWearData(wearData) then return end
    local skinRes = F.resolveLobbyWeaponSkinRes()
    wearData.depot_show_info = F.syncDepotShowWeaponFlags(wearData.depot_show_info)
    if not skinRes or skinRes <= 0 then return end
    wearData.mainWeaponInfo = wearData.mainWeaponInfo or {
        weaponResId = 0, weaponSkinId = 0,
        diyInfo = { diyWeaponId = 0, diyDefaultScheme = false, diyScheme = nil },
    }
    if wearData.mainWeaponInfo.weaponSkinId == skinRes
        and (tonumber(wearData.mainWeaponInfo.weaponResId) or 0) == 0 then
        return
    end
    wearData.mainWeaponInfo.weaponSkinId = skinRes
    wearData.mainWeaponInfo.weaponResId = 0
end

function F.equipSocialHandWeapon(avatar, skinRes)
    if not avatar or not skinRes or skinRes <= 0 then return end
    if SOCIAL.lastHandSkin == skinRes then return end
    SOCIAL.lastHandSkin = skinRes
    pcall(function()
        avatar:PutonEquipment(skinRes, nil, { bIsUse = true })
    end)
end

function F.shouldShowHandWeapon()
    local show = true
    pcall(function()
        local lds = require("client.slua.logic.wardrobe.logic_display_setting")
        if lds.data and lds.data.OpenGun ~= nil then
            show = lds.data.OpenGun ~= false
        end
    end)
    return show
end

function F.mergeInjectedOutfitIntoWearData(wearData)
    if not F.isMyWearData(wearData) then return end
    local outfitRes = F.resolveLobbyOutfitRes()
    if not outfitRes or outfitRes <= 0 then return end
    F.rememberLobbyOutfitRes(outfitRes)
    local AvatarData = require("client.logic.data.AvatarData")
    local converted = AvatarData.ConvertToAvatarCustom({ outfitRes, 0, 0 })
    if not converted then return end
    wearData.WearInfoList = wearData.WearInfoList or {}
    local replaced = false
    for i, e in ipairs(wearData.WearInfoList) do
        if e and e.ItemID and F.isSuitRes(e.ItemID) then
            wearData.WearInfoList[i] = converted
            replaced = true
            break
        end
    end
    if not replaced then
        table.insert(wearData.WearInfoList, converted)
    end
end

function F.mergeInjectedIntoWearData(wearData)
    if not wearData then return end
    F.mergeInjectedWeaponIntoWearData(wearData)
    F.mergeInjectedOutfitIntoWearData(wearData)
end

function F.reapplyLobbyEquipped()
    
    if not _G.LexusConfig.ModSkin then return end
    
    if not GameStatus or not GameStatus.IsInLobbyOrMainCity or not GameStatus.IsInLobbyOrMainCity() then
        return
    end
    F.syncWeaponCacheFromLobby()
    F.applyPersistSlotsToCache()
    local curPage = F.getLobbyCurPage()

    if ENUM_LobbyPageType and curPage == ENUM_LobbyPageType.Left then
        F.onSocialWearDirty(true)
        return
    end

    local cch = F.cache()
    if cch.outfitIns and F.isInjectedIns(cch.outfitIns) then
        F.putOnOutfit(cch.outfitIns)
    end
    if cch.hatIns and F.isInjectedIns(cch.hatIns) then
        F.putOnHat(cch.hatIns)
    end
    if cch.maskIns and F.isInjectedIns(cch.maskIns) then
        F.putOnRoleWear(cch.maskIns)
    end
    if cch.glassIns and F.isInjectedIns(cch.glassIns) then
        F.putOnRoleWear(cch.glassIns)
    end
    if cch.tshirtIns and F.isInjectedIns(cch.tshirtIns) then
        F.putOnRoleWear(cch.tshirtIns)
    end
    if cch.pantsIns and F.isInjectedIns(cch.pantsIns) then
        F.putOnRoleWear(cch.pantsIns)
    end
    if cch.shoesIns and F.isInjectedIns(cch.shoesIns) then
        F.putOnRoleWear(cch.shoesIns)
    end
    if cch.bagIns and F.isInjectedIns(cch.bagIns) then
        F.putOnRoleWear(cch.bagIns)
    end
    if cch.helmetIns and F.isInjectedIns(cch.helmetIns) then
        F.putOnRoleWear(cch.helmetIns)
    end
    if cch.parachuteIns then
        F.putOnParachute(cch.parachuteIns)
    end
    if cch.gliderIns then
        F.putOnGlider(cch.gliderIns)
    end
    if cch.glovesIns and F.isInjectedIns(cch.glovesIns) then
        F.putOnGloves(cch.glovesIns)
    end

    local mainWid = tonumber(DataMgr.Weapon_ID) or 0
    local w = mainWid > 0 and cch.weapons[mainWid] or nil
    if w and w.resID and w.resID > 0 then
        if w.insID and F.isInjectedIns(w.insID) then
            F.equipWeaponSkin(mainWid, w.insID)
        else
            pcall(function() DataMgr.InitWeaponData(mainWid, w.resID, w.insID or 0) end)
        end
    end

    pcall(function()
        local uid = tostring(DataMgr.roleData.uid)
        local LAM = require("client.logic.avatar.LobbyAvatarManager")
        local TAM = require("client.logic.avatar.logic_team_avatar_manager")
        if w and w.resID and w.resID > 0 and TAM.GetAvatarByUid(uid) then
            LAM.EquipWeapon(uid, { weaponId = mainWid, skinId = w.resID }, nil, true)
        end
    end)

    F.reapplyVehicleSlotsFromConfig(true)
    F.reapplyHallThemeFromConfig(true)
    F.reapplyWeaponsFromConfig()
    pcall(F.applyVehicleSkinsToPC)
end

F.scheduleLobbyReapplyOnce = function()
    if LOBBY.reapplyDone or LOBBY.reapplyScheduled then return end
    LOBBY.reapplyScheduled = true
    F.later(2.0, function()
        LOBBY.reapplyScheduled = false
        if LOBBY.reapplyDone then return end
        LOBBY.reapplyDone = true
        F.reapplyLobbyEquipped()
    end)
end

function F.hookLobbySwipePersistence()
    if _G.AddOutfitLobbySwipeHooked then return end
    _G.AddOutfitLobbySwipeHooked = true
    pcall(function()
        local BD = ModuleManager.GetModule(ModuleManager.DataModuleConfig.BasicDataAvatarWearInfo)
        local oRsp = BD.on_get_avatar_show_rsp
        BD.on_get_avatar_show_rsp = function(self, res, target_uid, data)
            oRsp(self, res, target_uid, data)
                if tonumber(target_uid) == tonumber(DataMgr.roleData.uid) then
                F.patchSelfWearCache(true)
                SOCIAL.forceAvatarRedraw = true
                SOCIAL.lastHandSkin = nil
                if ENUM_LobbyPageType and F.getLobbyCurPage() == ENUM_LobbyPageType.Left then
                    F.requestSocialAvatarRefresh()
                end
            end
        end
    end)

    pcall(function()
        local AC = require("client.slua.logic.avatar.avatar_common")
        local oGetWear = AC.GetWearDataFromRoleData
        AC.GetWearDataFromRoleData = function(roleData)
            local wearData = oGetWear(roleData)
            if wearData and roleData and tonumber(roleData.uid) == tonumber(DataMgr.roleData.uid)
                and F.isLobbyLeftPage() then
                F.mergeInjectedIntoWearData(wearData)
            end
            return wearData
        end
        local oUp = AC.UpdateAvatar
        AC.UpdateAvatar = function(avatar, wearData, isShowWeapon, isShowHelmet, isShowBag)
            if F.isMyWearData(wearData) and F.isLobbyLeftPage() then
                F.mergeInjectedIntoWearData(wearData)
            end
            local showGun = isShowWeapon and F.shouldShowHandWeapon()
            if wearData and wearData.depot_show_info then
                showGun = showGun and wearData.depot_show_info.weapon ~= false
            end
            if F.isMyWearData(wearData) and F.isLobbyLeftPage() then
                for _, e in ipairs(wearData.WearInfoList or {}) do
                    if e and e.ItemID and F.isInjectedRes(e.ItemID) and F.isSuitRes(e.ItemID) then
                        F.rememberLobbyOutfitRes(e.ItemID)
                        break
                    end
                end
            end
            local ret = oUp(avatar, wearData, showGun, isShowHelmet, isShowBag)
            if showGun and F.isMyWearData(wearData) and avatar and F.isLobbyLeftPage() then
                local skin = tonumber(wearData.mainWeaponInfo and wearData.mainWeaponInfo.weaponSkinId) or 0
                if skin <= 0 then skin = F.resolveLobbyWeaponSkinRes() or 0 end
                if skin > 0 then F.equipSocialHandWeapon(avatar, skin) end
            end
            return ret
        end
    end)

    pcall(function()
        local CA = require("client.logic.avatar.CoupleAvatar")
        local Cfg = require("client.slua.logic.lobby.Left.CoupleAvatarConfig")
        local oMulti = CA._UpdateMultiAvatar
        if oMulti then
            CA._UpdateMultiAvatar = function(self, avatar, avatarType)
                local isSelf = avatarType == Cfg.AvatarType.Self
                    and self.SelfUID and tostring(self.SelfUID) == tostring(DataMgr.roleData.uid)
                if isSelf and F.isLobbyLeftPage() then
                    pcall(function()
                        local BD = ModuleManager.GetModule(ModuleManager.DataModuleConfig.BasicDataAvatarWearInfo)
                        local d = BD:GetCacheData(tonumber(self.SelfUID))
                        if d then F.applyInjectedPspace(d) end
                    end)
                    if SOCIAL.forceAvatarRedraw then
                        self.CompareDataCache[avatarType] = nil
                        SOCIAL.forceAvatarRedraw = nil
                    end
                end
                oMulti(self, avatar, avatarType)
                if isSelf and F.isLobbyLeftPage() and self.isShowWeapon ~= false and F.shouldShowHandWeapon() then
                    local skin = F.resolveLobbyWeaponSkinRes()
                    if skin and skin > 0 then F.equipSocialHandWeapon(avatar, skin) end
                end
            end
        end
        local oHideCheck = CA.CheckSelfIsHideAvatar
        CA.CheckSelfIsHideAvatar = function(self, nSelfUId, tRoleData)
            if F.isLobbyLeftPage() and tostring(nSelfUId) == tostring(DataMgr.roleData.uid) then
                return false
            end
            return oHideCheck(self, nSelfUId, tRoleData)
        end

        local oUpdate = CA.Update
        CA.Update = function(self)
            if not F.isLobbyLeftPage() then
                return oUpdate(self)
            end
            local isSelf = self.SelfUID and tostring(self.SelfUID) == tostring(DataMgr.roleData.uid)
            local oHide = CA.HideAvatars
            if isSelf then
                CA.HideAvatars = function() end
            end
            local ok, err = pcall(oUpdate, self)
            CA.HideAvatars = oHide
        end

        local oRecv = CA.OnReceiveData
        CA.OnReceiveData = function(self, uid, data)
            if F.isLobbyLeftPage() and uid == self.SelfUID and tostring(uid) == tostring(DataMgr.roleData.uid) then
                if data then
                    F.applyInjectedPspace(data)
                else
                    data = F.buildLocalRoleDataForCoupleAvatar()
                end
            end
            return oRecv(self, uid, data)
        end
    end)

    pcall(function()
        if not EventSystem or not EventSystem.registEvent then return end
        if EVENTTYPE_LOBBY and EVENTID_SWITCHTO_PAGE_START then
            EventSystem:registEvent(EVENTTYPE_LOBBY, EVENTID_SWITCHTO_PAGE_START, function(_, _, toPage)
                if ENUM_LobbyPageType and toPage == ENUM_LobbyPageType.Left then
                    F.syncWeaponCacheFromLobby()
                    SOCIAL.lastHandSkin = nil
                    local o = F.resolveLobbyOutfitRes()
                    if o then F.rememberLobbyOutfitRes(o) end
                    F.patchSelfWearCache(true)
                    SOCIAL.forceAvatarRedraw = true
                end
            end)
        end
        if EVENTTYPE_LOBBY and EVENTID_SWITCHTO_PAGE_END then
            EventSystem:registEvent(EVENTTYPE_LOBBY, EVENTID_SWITCHTO_PAGE_END, function(_, _, _, toPage)
                if ENUM_LobbyPageType and toPage == ENUM_LobbyPageType.Left then
                    F.syncWeaponCacheFromLobby()
                    SOCIAL.lastHandSkin = nil
                    F.socialDebounce(0.45, function()
                        F.onSocialWearDirty(true)
                    end)
                elseif ENUM_LobbyPageType and toPage == ENUM_LobbyPageType.Mid then
                    SOCIAL.wearPatchKey = nil
                    F.invalidateLobbyResolved()
                    if not LOBBY.reapplyDone then
                        F.socialDebounce(0.5, F.scheduleLobbyReapplyOnce)
                    end
                end
            end)
        end
        if EVENTTYPE_LOBBY_SOCIAL and EVENTID_GOT_SOCIAL_LOBBY_SHOW_DATA then
            EventSystem:registEvent(EVENTTYPE_LOBBY_SOCIAL, EVENTID_GOT_SOCIAL_LOBBY_SHOW_DATA, function(_, _, nUId)
                if tonumber(nUId) == tonumber(DataMgr.roleData.uid) then
                    F.socialDebounce(0.2, function() F.patchSelfWearCache(false) end)
                end
            end)
        end
        if EVENTTYPE_WARDROBE and EVENTID_WARDROBE_UPDATE_CURRENT_PUT_ON_GUN then
            EventSystem:registEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_CURRENT_PUT_ON_GUN, function()
                SOCIAL.wearPatchKey = nil
                SOCIAL.snapshotKey = nil
                F.syncWeaponCacheFromLobby()
                
                local curPage = ENUM_LobbyPageType and F.getLobbyCurPage()
                if curPage == ENUM_LobbyPageType.Left then
                    F.socialDebounce(0.25, function() F.onSocialWearDirty(true) end)
                end

                F.socialDebounce(0.3, function()
                    if F.reapplyLobbyEquipped then F.reapplyLobbyEquipped() end
                end)
            end)
        end
    end)

    pcall(function()
        local lds = require("client.slua.logic.wardrobe.logic_display_setting")
        local oSwitch = lds.SwitchGun
        lds.SwitchGun = function(...)
            local r = oSwitch(...)
            SOCIAL.wearPatchKey = nil
            
            local curPage = ENUM_LobbyPageType and F.getLobbyCurPage()
            if curPage == ENUM_LobbyPageType.Left then
                F.socialDebounce(0.2, function() F.onSocialWearDirty(true) end)
            end

            F.socialDebounce(0.3, function()
                if F.reapplyLobbyEquipped then F.reapplyLobbyEquipped() end
            end)
            
            return r
        end
    end)
end

function F.hookDepotInit()
    pcall(function()
        local WDE = require("client.slua.logic.wardrobe.WardrobeDataEntity")
        if WDE._AddOutfitInitHooked then return end
        WDE._AddOutfitInitHooked = true
        local orig = WDE.InitData
        WDE.InitData = function(self, pkg)
            orig(self, pkg)
            _G.AddOutfitUnexpireDone = false
            pcall(function()
                if F.injectAll(self) then
                    F.scheduleInjectRefresh()
                    LOBBY.reapplyDone = false
                    LOBBY.reapplyScheduled = false
                    F.scheduleLobbyReapplyOnce()
                end
            end)
        end
    end)
end

function F.hookWardrobeData()
    pcall(function()
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        if wd._AddOutfitDataHooked then return end
        wd._AddOutfitDataHooked = true
        local function wrapGet(name)
            local o = wd[name]
            if not o then return end
            wd[name] = function(self, insID, ...)
                insID = tonumber(insID)
                local r
                if F.isInjectedIns(insID) then
                    local e = F.getEntity()
                    if e then r = e:GetDataByInsID(insID) end
                else
                    r = o(self, insID, ...)
                end
                if r and (F.isInjectedIns(insID) or F.isInjectedRes(r.resID or r.res_id)) then
                    r.expire_ts = 0
                    r.expireTS = 0
                    r.valid_hours = 0
                end
                return r
            end
        end
        wrapGet("GetHallDepotItemDataByInsID")
        wrapGet("GetValidHallDepotItemDataByInsID")
        local function wrapBool(name)
            local o = wd[name]
            if not o then return end
            wd[name] = function(self, id, ...)
                if F.isInjectedRes(tonumber(id)) or F.isInjectedIns(tonumber(id)) then return true end
                return o(self, id, ...)
            end
        end
        wrapBool("HasItem")
        wrapBool("HasValidItem")
        wrapBool("CheckHasPermanentItem")
    end)
end

function F.hookPageFilter()
    pcall(function()
        local wl = require("client.slua.logic.wardrobe.logic_wardrobe_new")
        if wl._AddOutfitPageFilterHooked then return end
        wl._AddOutfitPageFilterHooked = true
        local o1 = wl.IsValidCurrentPageItem
        wl.IsValidCurrentPageItem = function(self, mainTab, subTab, v, t)
            if v and F.isInjectedRes(v.resID) then
                local itemTab = tonumber(v.subTabType) or F.wardrobeTab(v.resID)
                if itemTab and itemTab == subTab then
                    if mainTab == PAGE_AVATAR or mainTab == PAGE_VEHICLE then return true end
                    if mainTab == PAGE_PARACHUTE and F.isHallThemeRes(v.resID) then return true end
                end
            end
            return o1(self, mainTab, subTab, v, t)
        end
        local o2 = wl.IsCanUse
        wl.IsCanUse = function(self, resId)
            if F.isInjectedRes(resId) then return true end
            return o2(self, resId)
        end
        local o3 = wl.IsCharacterUse
        wl.IsCharacterUse = function(self, resId)
            if F.isInjectedRes(resId) then return true end
            return o3(self, resId)
        end
        local o4 = wl.GetWardrobeInsIdByResId
        wl.GetWardrobeInsIdByResId = function(self, resid)
            resid = tonumber(resid)
            if F.isInjectedRes(resid) then return R.resToIns[resid] end
            return o4(self, resid)
        end
    end)
end

function F.hookArmory()
    pcall(function()
        local Arm = require("client.logic.armory.logic_armory")
        if Arm._AddOutfitArmoryHooked then return end
        Arm._AddOutfitArmoryHooked = true
        local oa = Arm.get_weapon_skin_list_rsp
        Arm.get_weapon_skin_list_rsp = function(a, b, c, d)
            oa(a, b, c, d)
            F.mergeInjectedArmorySkins()
        end
        local oi = Arm.install_weapon_skin
        Arm.install_weapon_skin = function(cd, wid, ins)
            ins = tonumber(ins)
            if F.isWeaponSkinIns(ins) then
                wid = tonumber(F.weaponIdFromSkin(R.insToRes[ins]) or wid)
                F.equipWeaponSkin(wid, ins)
                return
            end
            return oi(cd, wid, ins)
        end
    end)
    pcall(function()
        local AH = require("client.network.Protocol.ArmoryHandler")
        if AH._AddOutfitArmorySendHooked then return end
        AH._AddOutfitArmorySendHooked = true
        local o = AH.send_install_weapon_skin
        AH.send_install_weapon_skin = function(cd, wid, ins)
            ins = tonumber(ins)
            if F.isWeaponSkinIns(ins) then
                wid = tonumber(F.weaponIdFromSkin(R.insToRes[ins]) or wid)
                F.equipWeaponSkin(wid, ins)
                return
            end
            return o(cd, wid, ins)
        end
    end)
end

function F.hookGunSkinId()
    pcall(function()
        local wgl = require("client.slua.logic.wardrobe.logic_wardrobe_gun")
        if wgl._AddOutfitGunSkinHooked then return end
        wgl._AddOutfitGunSkinHooked = true
        local o = wgl.GetSkinIdByWeaponID
        wgl.GetSkinIdByWeaponID = function(self, wid)
            local c = F.cache()
            local w = c.weapons[wid]
            if w and F.isWeaponSkinIns(w.insID) then return w.insID end
            local Arm = require("client.logic.armory.logic_armory")
            if Arm.rsp_list and Arm.rsp_list.install_list and Arm.rsp_list.install_list[wid] then
                local sid = Arm.rsp_list.install_list[wid].skin_id
                if sid and F.isWeaponSkinIns(sid) then return sid end
            end
            return o(self, wid)
        end
    end)
end

function F.hookPutOn()
    pcall(function()
        local WRH = require("client.network.Protocol.WardRobeHandler")
        if WRH._AddOutfitPutOnHooked then return end
        WRH._AddOutfitPutOnHooked = true
        local o = WRH.send_depot_put_on_req
        WRH.send_depot_put_on_req = function(insID, extra)
            insID = tonumber(insID)
            if F.tryLocalWearByIns(insID) then return end
            return o(insID, extra)
        end
    end)
end

function F.hookPutDown()
    pcall(function()
        local WRH = require("client.network.Protocol.WardRobeHandler")
        if WRH._AddOutfitPutDownHooked then return end
        WRH._AddOutfitPutDownHooked = true
        local o = WRH.send_depot_put_down_req
        WRH.send_depot_put_down_req = function(insID)
            if F.isInjectedIns(tonumber(insID)) then
                F.takeOffInjected(insID)
                return
            end
            return o(insID)
        end
        local ob = WRH.send_depot_batch_put_down_req
        WRH.send_depot_batch_put_down_req = function(instid_list)
            local rest = {}
            for _, id in ipairs(instid_list or {}) do
                if F.isInjectedIns(tonumber(id)) then
                    F.takeOffInjected(id)
                else
                    rest[#rest + 1] = id
                end
            end
            if #rest > 0 then return ob(rest) end
        end
    end)
end

function F.hookVehicleSwitchEffect()
    if _G.AddOutfitVehSwitchHooked then return end
    pcall(function()
        local VAC = require("GameLua.GameCore.Module.Vehicle.Component.VehicleAvatarComponent")
        local impl = VAC and VAC.__inner_impl
        if not impl or impl._AddOutfitVehSwitchHooked then return end
        impl._AddOutfitVehSwitchHooked = true

        if not _G.AddOutfitVehOrigCanSwitch then
            _G.AddOutfitVehOrigCanSwitch = impl.CheckCanPlaySkinSwitchEffect
        end
        impl.CheckCanPlaySkinSwitchEffect = function(self, curVehicleId, lastVehicleId)
            
            if not _G.LexusConfig.ModSkin then 
                if _G.AddOutfitVehOrigCanSwitch then return _G.AddOutfitVehOrigCanSwitch(self, curVehicleId, lastVehicleId) end
                return false
            end
            if self.IsLobbyActor and self:IsLobbyActor() then return false end
            if not F.isInRealMatch() then return false end
            return true
        end

        if not _G.AddOutfitVehOrigShowSwitch then
            _G.AddOutfitVehOrigShowSwitch = impl.ShowVehicleSwitchEffect
        end
        impl.ShowVehicleSwitchEffect = function(self)
            
            if not _G.LexusConfig.ModSkin then 
                if _G.AddOutfitVehOrigShowSwitch then return _G.AddOutfitVehOrigShowSwitch(self) end
                return false
            end
            if self.IsLobbyActor and self:IsLobbyActor() then return false end
            if not F.isInRealMatch() then return false end
            if not self.curSwitchEffectId or self.curSwitchEffectId <= 0 then
                self.curSwitchEffectId = VEH_SWITCH_EFFECT_ID
            end
            local vehicleActor = self:GetOwner()
            if not slua.isValid(vehicleActor) then return false end
            if self.uSwitchEffectActor then
                self:StopSkinSwitchEffect()
                pcall(function() self.uSwitchEffectActor:K2_DestroyActor() end)
                self.uSwitchEffectActor = nil
            end
            if not self.lastEquipedAvatarId or self.lastEquipedAvatarId <= 0 then
                local defId = 0
                pcall(function() defId = self:GetDefaultAvatarID() or 0 end)
                self.lastEquipedAvatarId = vehicleActor.ClientUsedAvatarID or defId or 0
            end
            local currentAvatarID = vehicleActor.ClientUsedAvatarID or self.lastEquipedAvatarId or 0
            local bIsLobbyActor = self:IsLobbyActor()
            local world = slua_GameFrontendHUD:GetWorld()
            local VehiclePlateLicenseUtil = require("GameLua.Activity.Commercialize.GamePlay.Vehicle.VehiclePlateLicenseUtil")
            local SkinSwitchEffectActorPath = VehiclePlateLicenseUtil.GetSwitchEffectActorPath()
            local BP_DissolveVehicleClass = import(SkinSwitchEffectActorPath)
            self.uSwitchEffectActor = world:SpawnActor(BP_DissolveVehicleClass, nil, nil, nil)
            if not slua.isValid(self.uSwitchEffectActor) then
                self.uSwitchEffectActor = nil
                return false
            end
            self.uSwitchEffectActor:K2_AttachToActor(vehicleActor, "None", 1, 1, 1, false)
            self.uSwitchEffectActor:K2_SetActorRelativeLocation(FVector(0, 0, 0), false, nil, false)
            self.uSwitchEffectActor:K2_SetActorRelativeRotation(FRotator(0, 0, 0), false, nil, false)
            pcall(function() self:HideParticles() end)
            self:ChangeFakeSwitchVehicleAvatar(self.uSwitchEffectActor.Mesh, self.lastEquipedAvatarId)
            self.uSwitchEffectActor:SetAnimInsAndAnimState(self.uOldVehicleMeshAnimClass, vehicleActor)
            self.uSwitchEffectActor:StartVehicleSwitchEffect(
                vehicleActor, self.curSwitchEffectId, self.lastEquipedAvatarId, currentAvatarID, bIsLobbyActor)
            self.uOldVehicleMeshAnimClass = nil
            return true
        end

        if not _G.AddOutfitVehOrigBeginPlay then
            _G.AddOutfitVehOrigBeginPlay = impl.ReceiveBeginPlay
        end
        local oBegin = _G.AddOutfitVehOrigBeginPlay
        impl.ReceiveBeginPlay = function(self)
            oBegin(self)
            pcall(function()
                if self.uSwitchEffectActor then
                    self:StopSkinSwitchEffect()
                    pcall(function() self.uSwitchEffectActor:K2_DestroyActor() end)
                    self.uSwitchEffectActor = nil
                end
                self.lastEquipedAvatarId = 0
                if self.IsLobbyActor and self:IsLobbyActor() then
                    self.curSwitchEffectId = 0
                elseif F.isInRealMatch() then
                    self.curSwitchEffectId = VEH_SWITCH_EFFECT_ID
                else
                    self.curSwitchEffectId = 0
                end
            end)
        end

        if impl.LuaIsAssetsAlreadyAvailable and not _G.AddOutfitVehOrigAssets then
            _G.AddOutfitVehOrigAssets = impl.LuaIsAssetsAlreadyAvailable
            impl.LuaIsAssetsAlreadyAvailable = function(self, avatarId)
                if _G.LexusConfig.ModSkin and F.isVehicleSkinAllowed(tonumber(avatarId)) then return true end
                return _G.AddOutfitVehOrigAssets(self, avatarId)
            end
        end

        _G.AddOutfitVehSwitchHooked = true
    end)
end

function F.hookVehicleChassisLight()
    if _G.AddOutfitVehChassisHooked then return end
    pcall(function()
        local LIC = require("GameLua.Activity.Commercialize.Actor.ActorComponent.BP_VehicleLicenseComponentBase")
        if LIC and LIC.CheckHasVehicleDownloaded and not _G.AddOutfitVehOrigLicDownload then
            _G.AddOutfitVehOrigLicDownload = LIC.CheckHasVehicleDownloaded
            LIC.CheckHasVehicleDownloaded = function(self, itemID)
                local id = tonumber(itemID)
                if F.isVehicleSkinAllowed(id) or F.isChassisLightId(id) then return true end
                return _G.AddOutfitVehOrigLicDownload(self, itemID)
            end
        end
    end)
    pcall(function()
        local LVF = ModuleManager.GetModule(ModuleManager.LobbyModuleConfig.LogicVehicleExtendedFeature)
        if not LVF or LVF._AddOutfitChassisHooked then return end
        LVF._AddOutfitChassisHooked = true

        if not _G.AddOutfitVehOrigGetFeature then
            _G.AddOutfitVehOrigGetFeature = LVF.CheckHasGetFeatureItem
        end
        LVF.CheckHasGetFeatureItem = function(self, featureId)
            if F.isChassisLightId(featureId) then return true end
            return _G.AddOutfitVehOrigGetFeature(self, featureId)
        end

        if not _G.AddOutfitVehOrigEquippedFeature then
            _G.AddOutfitVehOrigEquippedFeature = LVF.CheckHasEquippedItem
        end
        LVF.CheckHasEquippedItem = function(self, featureId, vehicleId)
            
            if _G.LexusConfig and _G.LexusConfig.ModSkin ~= false then
                if F.isChassisLightId(featureId) then
                    return F.getDesiredChassisLight(vehicleId) == tonumber(featureId)
                end
            end
            return _G.AddOutfitVehOrigEquippedFeature(self, featureId, vehicleId)
        end

        if not _G.AddOutfitVehOrigEquipChassisData then
            _G.AddOutfitVehOrigEquipChassisData = LVF.GetEquipedChassisLightData
        end
        LVF.GetEquipedChassisLightData = function(self, vehicleId, source)
            
            if _G.LexusConfig and _G.LexusConfig.ModSkin ~= false then
                local our = F.getDesiredChassisLight(vehicleId)
                if our then return our end
            end
            return _G.AddOutfitVehOrigEquipChassisData(self, vehicleId, source)
        end

        if not _G.AddOutfitVehOrigChassisLightData then
            _G.AddOutfitVehOrigChassisLightData = LVF.GetVehicleChassisLightData
        end
        LVF.GetVehicleChassisLightData = function(self, uid, vehicleId, position, source)
            
            if _G.LexusConfig and _G.LexusConfig.ModSkin ~= false then
                if uid and DataMgr and DataMgr.roleData and tonumber(uid) == tonumber(DataMgr.roleData.uid) then
                    local our = F.getDesiredChassisLight(vehicleId)
                    if our then return our end
                end
            end
            return _G.AddOutfitVehOrigChassisLightData(self, uid, vehicleId, position, source)
        end

        if not _G.AddOutfitVehOrigPutOnFeature then
            _G.AddOutfitVehOrigPutOnFeature = LVF.PutOnVehicleFeature
        end
        LVF.PutOnVehicleFeature = function(self, featureId, vehicleId)
            featureId = tonumber(featureId)
            vehicleId = tonumber(vehicleId)
            if F.isChassisLightId(featureId) then
                F.saveChassisLight(vehicleId, featureId)
                self.equip_chassis_light = self.equip_chassis_light or {}
                if vehicleId and vehicleId > 0 then
                    self.equip_chassis_light[vehicleId] = featureId
                end
                return
            end
            return _G.AddOutfitVehOrigPutOnFeature(self, featureId, vehicleId)
        end

        if not _G.AddOutfitVehOrigPutOffFeature then
            _G.AddOutfitVehOrigPutOffFeature = LVF.PutOffVehicleFeature
        end
        LVF.PutOffVehicleFeature = function(self, featureId, vehicleId)
            featureId = tonumber(featureId)
            vehicleId = tonumber(vehicleId)
            if F.isChassisLightId(featureId) then
                PERSIST.configChassisLightMap = PERSIST.configChassisLightMap or {}
                if vehicleId and vehicleId > 0 then
                    PERSIST.configChassisLightMap[vehicleId] = nil
                end
                if self.equip_chassis_light and vehicleId then
                    self.equip_chassis_light[vehicleId] = nil
                end
                F.persistMarkDirty()
                return
            end
            return _G.AddOutfitVehOrigPutOffFeature(self, featureId, vehicleId)
        end
    end)
    _G.AddOutfitVehChassisHooked = true
end

function F.hookVehicles()
    F.hookVehicleSwitchEffect()
    F.hookVehicleChassisLight()
    pcall(function()
        local WV = require("client.slua.umg.Wardrobe.subtab_vehicles")
        if not WV or WV._AddOutfitVehClickHooked then return end
        WV._AddOutfitVehClickHooked = true
        local oClick = WV.ClickItem
        WV.ClickItem = function(self, vehicleSkin, bForceUsing)
            if vehicleSkin and F.isInjectedRes(vehicleSkin.res_id) then
                vehicleSkin.expireTS = 0
                vehicleSkin.expire_ts = 0
            end
            return oClick(self, vehicleSkin, bForceUsing)
        end
        local oDrop = WV.OnVehicleSlotDrop
        if oDrop then
            WV.OnVehicleSlotDrop = function(self, DragWidget, Index, DragDropData)
                pcall(function()
                    local ins = DragDropData and DragDropData.ins_id
                    if F.isInjectedIns(tonumber(ins)) then
                        F.ensureInjectedItemAlive(nil, nil, ins)
                    end
                end)
                return oDrop(self, DragWidget, Index, DragDropData)
            end
        end
    end)
    pcall(function()
        local WNH = require("client.network.Protocol.WardrobeNewHandler")
        if WNH._AddOutfitVehicleHooked then return end
        WNH._AddOutfitVehicleHooked = true
        local oMod = WNH.send_depot_modify_combat_vehicle_req
        WNH.send_depot_modify_combat_vehicle_req = function(instid, slot_index, ope_type)
            if F.modifyInjectedVehicleSlot(instid, slot_index, ope_type == true) then return end
            return oMod(instid, slot_index, ope_type)
        end
        local oRsp = WNH.on_depot_modify_combat_vehicle_rsp
        WNH.on_depot_modify_combat_vehicle_rsp = function(err_code, knapsack_vst)
            if err_code == 0 or err_code == NET_OK then
                knapsack_vst = F.mergeInjectedIntoVehicleSlotList(knapsack_vst)
            end
            oRsp(err_code, knapsack_vst)
            if err_code == 0 or err_code == NET_OK then
                F.syncVehicleSlotsToDataMgr()
                F.equipVehicleTypesFromConfig(PERSIST.configVehicleSlots)
                if not (_G.AddOutfitLobbyVeh and _G.AddOutfitLobbyVeh.manual) then
                    pcall(F.applyVehicleSkinsToPC)
                end
                F.persistMarkDirty()
            end
        end
    end)
    pcall(function()
        local gsm = ModuleManager.GetModule(ModuleManager.LobbyModuleConfig.golden_suit_module)
        if gsm and gsm.VehicleNeedClothes and not gsm._AddOutfitVehClothesHooked then
            gsm._AddOutfitVehClothesHooked = true
            local o = gsm.VehicleNeedClothes
            gsm.VehicleNeedClothes = function(self, vehicleId)
                vehicleId = tonumber(vehicleId)
                if vehicleId and F.isInjectedRes(vehicleId) then return 0 end
                return o(self, vehicleId)
            end
        end
    end)
    pcall(function()
        local mod = require("GameLua.Activity.Commercialize.GamePlay.CommerAvatarDataUtil")
        if mod._FillVehicleSkinList then
            if not _G.AddOutfitVehFillOrig then
                _G.AddOutfitVehFillOrig = mod._FillVehicleSkinList
            end
            local o = _G.AddOutfitVehFillOrig
            mod._FillVehicleSkinList = function(self, playerInfo, uPlayerController)
                F.mergeVstIntoPlayerInfo(playerInfo)
                return o(self, playerInfo, uPlayerController)
            end
            mod._AddOutfitFillVehHooked = true
        end
    end)
    pcall(function()
        local classMod = require("GameLua.Mod.BaseMod.Client.InGameUI.VehicleControl.VehicleSkinItem")
        if not classMod or not classMod.__inner_impl then return end
        local impl = classMod.__inner_impl
        if not _G.AddOutfitVehOrigClick then
            _G.AddOutfitVehOrigClick = impl.OnClickSkinButton
        end
        local oClick = _G.AddOutfitVehOrigClick
        impl.OnClickSkinButton = function(self)
            
            if not _G.LexusConfig.ModSkin then
                if oClick then return oClick(self) end
                return
            end

            local resID = tonumber(self.resID)
            if resID and resID > 0 then
                if F.matchApplyVehicleSkin(resID) then
                    pcall(function()
                        if EVENTYPE_INGAME_VEHICLE_CONTROL_PANEL and EVENTID_CHANGE_VEHICLESKIN_BUTTON_CLICK then
                            EventSystem:postEvent(EVENTYPE_INGAME_VEHICLE_CONTROL_PANEL, EVENTID_CHANGE_VEHICLESKIN_BUTTON_CLICK)
                        end
                    end)
                end
                return
            end
            return oClick(self)
        end
        if not _G.AddOutfitVehOrigRefresh then
            _G.AddOutfitVehOrigRefresh = impl.OnRefresh
        end
        local oRefresh = _G.AddOutfitVehOrigRefresh
        impl.OnRefresh = function(self, resID, selectIndex)
            oRefresh(self, resID, selectIndex)
            if self.resID and tonumber(self.resID) and tonumber(self.resID) > 0 then
                if F.isResourcesReady(self.resID) then
                    pcall(function()
                        local PufferConst = require("client.slua.logic.download.puffer_const")
                        self.dowloadState = PufferConst.ENUM_DownloadState.Done
                        self.UIRoot.Image_Download:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed)
                        self:SetWidgetVisible(self.UIRoot.Image_Mask, false)
                    end)
                else
                    F.requestResourceDownload(self.resID)
                end
            end
        end
        classMod._AddOutfitSkinClickHooked = true
    end)
    pcall(function()
        local utilMod = require("GameLua.Activity.Commercialize.GamePlay.Vehicle.VehiclePlateLicenseUtil")
        if utilMod.CheckHasUnLockFeature and not utilMod._AddOutfitVehPlateHooked then
            utilMod._AddOutfitVehPlateHooked = true
            local orig = utilMod.CheckHasUnLockFeature
            utilMod.CheckHasUnLockFeature = function(ft, uid, itemId)
                local id = tonumber(itemId)
                if F.isVehicleSkinAllowed(id) or F.isChassisLightId(id) then return true end
                return orig(ft, uid, itemId)
            end
        end
    end)
    pcall(function()
        local panelMod = require("GameLua.Mod.BaseMod.Client.InGameUI.VehicleControl.VehicleSkinAndMusicPanel")
        if panelMod and panelMod.__inner_impl and not panelMod._AddOutfitInitSkinHooked then
            panelMod._AddOutfitInitSkinHooked = true
            local o = panelMod.__inner_impl.InitSkinList
            panelMod.__inner_impl.InitSkinList = function(self)
                F.applyVehicleSkinsToPC(F.getPC())
                return o(self)
            end
        end
    end)
    pcall(function()
        local VUC = require("GameLua.GameCore.Module.Vehicle.Component.VehicleUserComponent")
        if not VUC then return end
        if not _G.AddOutfitVehOrigEnter then
            _G.AddOutfitVehOrigEnter = VUC.SendUIMsgWhenEnterVehicleCompleted
        end
        local oEnter = _G.AddOutfitVehOrigEnter
        VUC.SendUIMsgWhenEnterVehicleCompleted = function(self)
            oEnter(self)
            pcall(function()
                if slua.isValid(self.Vehicle) then
                    F.autoApplyVehicleSkinOnEnter(self.Vehicle)
                end
            end)
        end
        VUC._AddOutfitEnterVehHooked = true
    end)
end

function F.hookWeaponWear()
    pcall(function()
        local HT = require("client.logic.lobby.hall_theme_utils")
        local o = HT.IsWeaponWear
        HT.IsWeaponWear = function(insId)
            insId = tonumber(insId)
            if F.isInjectedIns(insId) then
                local c = F.cache()
                local Arm = require("client.logic.armory.logic_armory")
                for wid, w in pairs(c.weapons) do
                    if tonumber(w.insID) == insId then
                        if Arm.rsp_list and Arm.rsp_list.install_list and Arm.rsp_list.install_list[wid] then
                            return tonumber(Arm.rsp_list.install_list[wid].skin_id) == insId
                        end
                        return true
                    end
                end
            end
            return o(insId)
        end
    end)
end

function F.hookNotice()
    pcall(function()
        if DataMgr and not DataMgr._AddOutfitExpireHooked then
            DataMgr._AddOutfitExpireHooked = true
            local oValid = DataMgr.IsValidTime
            DataMgr.IsValidTime = function(expireTS)
                if expireTS == nil or tonumber(expireTS) == 0 then return true end
                if oValid and oValid(expireTS) then return true end
                local inMatch = false
                pcall(function()
                    inMatch = GameStatus and GameStatus.IsInFightingStatus and GameStatus.IsInFightingStatus()
                end)
                if not inMatch then return true end
                return false
            end
        end
    end)
end

function F.wrapWardrobeClick(classMod, key)
    if not classMod or not classMod[key] or classMod["_AddOutfitWrap_" .. key] then return end
    classMod["_AddOutfitWrap_" .. key] = true
    local orig = classMod[key]
    classMod[key] = function(self, widget, index)
        local itemData = self.LoopScrollGrid_Normal and self.LoopScrollGrid_Normal:GetItemData(index)
        if itemData then
            F.clearItemExpire(itemData, itemData.ins_id, itemData.res_id)
            F.ensureDepotItemValid(itemData.ins_id, itemData.res_id)
        end
        return orig(self, widget, index)
    end
end

function F.hookWardrobeWearClicks()
    if _G.AddOutfitWearClickHooked then return end
    _G.AddOutfitWearClickHooked = true
    F.hookNotice()
    pcall(function()
        local avatarClass = require("client.slua.umg.Wardrobe.subtab_avatar")
        F.wrapWardrobeClick(avatarClass, "OnClickItem")
        F.wrapWardrobeClick(avatarClass, "ClickAvatarItem")
    end)
    pcall(function()
        local suitClass = require("client.slua.umg.Wardrobe.subtab_suit")
        F.wrapWardrobeClick(suitClass, "OnClickItem")
    end)
    pcall(function()
        local bagClass = require("client.slua.umg.Wardrobe.subtab_bag")
        F.wrapWardrobeClick(bagClass, "OnClickItem")
    end)
end

function F.hookAvatarValid()
    pcall(function()
        local path = "GameLua.Mod.Library.GamePlay.Avatar.Component.CharacterAvatarComponent"
        local comp = require(path)
        if comp and comp.CheckItemValid then
            local o = comp.CheckItemValid
            comp.CheckItemValid = function(self, resID)
                if F.isInjectedRes(resID) then return true end
                return o(self, resID)
            end
        end
    end)
end

function F.isInRealMatch()
    local ok, r = pcall(function()
        return GameStatus and GameStatus.IsInFightingStatus and GameStatus.IsInFightingStatus()
    end)
    return ok and r == true
end

function F.getLocalChar()
    local ok, GD = pcall(require, "GameLua.GameCore.Data.GameplayData")
    if not ok or not GD then return nil end
    local char = GD.GetPlayerCharacter()
    if char and slua.isValid(char) then return char end
    return nil
end

function F.getWAC(char)
    local w = char and char.GetCurrentWeapon and char:GetCurrentWeapon()
    if slua.isValid(w) and slua.isValid(w.WeaponAvatarComponent) then
        return w.WeaponAvatarComponent
    end
    return nil
end

function F.notify(msg)
    if not DEBUG then return end
    pcall(function() if ShowNotice then ShowNotice("[AddOutfit] " .. tostring(msg)) end end)
end

function F.getDesiredOutfit()
    if MATCH_CONFIG.outfitRes and MATCH_CONFIG.outfitRes > 0 then
        return MATCH_CONFIG.outfitRes
    end
    local wornSuitRes
    pcall(function()
        local _, res = F.findWornInsBySubType(OUTFIT_SUB, function(r) return F.isSuitRes(r) end)
        wornSuitRes = tonumber(res)
    end)
    if wornSuitRes and wornSuitRes > 0 then return wornSuitRes end
    local tshirtWorn = false
    pcall(function()
        local ins = F.findWornInsBySubType(OUTFIT_SUB, function(r) return F.isTshirtRes(r) end)
        tshirtWorn = ins ~= nil
    end)
    if tshirtWorn then return nil end
    F.syncBodyCacheFromLobby()
    local c = F.cache()
    return c.outfitRes
end

function F.matchApplyOutfit(char)
    local outfitRes = F.getDesiredOutfit()
    if not outfitRes then return true end
    if not F.isResourcesReady(outfitRes) then
        F.requestResourceDownload(outfitRes)
        return false
    end
    local comp = F.getAvatarComp2(char)
    if not comp then return false end
    local ok = F.setMakeSkin(comp, outfitRes, F.CUST_SLOT.ClothesEquipemtSlot, { allowPutOn = true })
    return ok
end

function F.getDesiredHat()
    if MATCH_CONFIG.hatRes and tonumber(MATCH_CONFIG.hatRes) > 0 then
        return tonumber(MATCH_CONFIG.hatRes)
    end
    F.syncHatCacheFromLobby()
    local h = F.cache().hatRes
    if h and tonumber(h) > 0 then return tonumber(h) end
    return tonumber(_G.AddOutfitLastLobbyHatRes) or nil
end

function F.ensureSkinDownload(resID)
    resID = tonumber(resID)
    if not resID or resID <= 0 then return end
    _G.skinIdCache = _G.skinIdCache or {}
    if not _G.skinIdCache[resID] then
        F.requestResourceDownload(resID)
        _G.skinIdCache[resID] = true
    end
end

function F.syncGlobalWearSkins()
    _G.CustSlotType = F.CUST_SLOT
    _G.skinIdCache = _G.skinIdCache or {}
    _G.HatSkin = tonumber(F.getDesiredHat()) or 0
    local outfit = F.getDesiredOutfit()
    _G.SuitSkin = tonumber(outfit)
        or tonumber(F.getDesiredWear("tshirtRes", "tshirtRes", "AddOutfitLastLobbyTshirtRes", F.syncBodyCacheFromLobby))
        or 0
    _G.PantsSkin = tonumber(F.getDesiredWear("pantsRes", "pantsRes", "AddOutfitLastLobbyPantsRes", F.syncBodyCacheFromLobby)) or 0
    _G.ShoesSkin = tonumber(F.getDesiredWear("shoesRes", "shoesRes", "AddOutfitLastLobbyShoesRes", F.syncBodyCacheFromLobby)) or 0
    _G.GlovesSkin = tonumber(F.getDesiredWear("glovesRes", "glovesRes", "AddOutfitLastLobbyGlovesRes", F.syncBodyCacheFromLobby)) or 0
    _G.MaskSkin = tonumber(F.getDesiredMask()) or 0
    _G.GlassSkin = tonumber(F.getDesiredGlass()) or 0
    _G.GliderSkin = tonumber(F.getDesiredGliderRes()) or 0
    _G.ParachuteSkin = tonumber(F.getDesiredParachuteRes()) or 0
end

function F.setMakeSkinAtIndex(comp, applyIdx, resID, slotID)
    resID = tonumber(resID)
    slotID = tonumber(slotID)
    applyIdx = tonumber(applyIdx)
    if not comp or not slua.isValid(comp) or not resID or resID <= 0 or not slotID or applyIdx == nil then
        return false
    end
    local changed = false
    pcall(function()
        local net = comp.NetAvatarData
        if not net then return end
        local applyData = net.SlotSyncData
        if not applyData or not slua.isValid(applyData) then return end
        local equipment = applyData:Get(applyIdx)
        if equipment and equipment.SlotID == slotID then
            local cur = tonumber(equipment.ItemId) or tonumber(equipment.ItemID) or 0
            if cur ~= resID then
                F.ensureSkinDownload(resID)
                equipment.ItemId = resID
                if equipment.ItemID ~= nil then equipment.ItemID = resID end
                applyData:Set(applyIdx, equipment)
                changed = true
            end
        end
    end)
    return changed
end

function F.applySlotSkinBatch(comp, entries, opts)
    opts = opts or {}
    if not comp or not slua.isValid(comp) or not entries then return false end
    local changed, anyOk = false, false
    pcall(function()
        local net = comp.NetAvatarData
        if not net then return end
        local applyData = net.SlotSyncData
        if not applyData or not slua.isValid(applyData) then return end
        local num = applyData:Num()
        for _, e in ipairs(entries) do
            local itemId, slotId = tonumber(e[1]), tonumber(e[2])
            if itemId and itemId > 0 and slotId then
                F.ensureSkinDownload(itemId)
                for i = 0, num - 1 do
                    local equipment = applyData:Get(i)
                    if equipment and equipment.SlotID == slotId then
                        local cur = tonumber(equipment.ItemId) or tonumber(equipment.ItemID) or 0
                        if cur == itemId then
                            anyOk = true
                        elseif cur ~= itemId then
                            equipment.ItemId = itemId
                            if equipment.ItemID ~= nil then equipment.ItemID = itemId end
                            applyData:Set(i, equipment)
                            changed = true
                            anyOk = true
                        end
                        break
                    end
                end
            end
        end
        if (changed or opts.forceRep) and comp.OnRep_BodySlotStateChanged then
            comp:OnRep_BodySlotStateChanged()
        end
    end)
    return anyOk or changed
end

function F.setMakeSkin(comp, resID, slotID, opts)
    
    if not _G.LexusConfig.ModSkin and tonumber(resID) and tonumber(resID) > 1000000 then return false end

    opts = opts or {}
    slotID, resID = tonumber(slotID), tonumber(resID)
    if not comp or not slua.isValid(comp) or not slotID or not resID or resID <= 0 then return false end
    local changed = false
    local already = false
    pcall(function()
        local net = comp.NetAvatarData
        if not net then return end
        local applyData = net.SlotSyncData
        if not applyData or not slua.isValid(applyData) then return end
        local num = applyData:Num()
        for i = 0, num - 1 do
            local equipment = applyData:Get(i)
            if equipment and equipment.SlotID == slotID then
                local cur = tonumber(equipment.ItemId) or tonumber(equipment.ItemID) or 0
                if cur == resID then
                    already = true
                elseif cur ~= resID then
                    F.ensureSkinDownload(resID)
                    equipment.ItemId = resID
                    if equipment.ItemID ~= nil then equipment.ItemID = resID end
                    applyData:Set(i, equipment)
                    changed = true
                end
                break
            end
        end
        if changed and not opts.skipRep and comp.OnRep_BodySlotStateChanged then
            comp:OnRep_BodySlotStateChanged()
        end
        if opts.inAir and comp.PutOnCustomEquipmentByID then
            comp:PutOnCustomEquipmentByID(resID)
        end
    end)
    if already or changed then return true end
    if opts.allowPutOn and comp.PutOnCustomEquipmentByID then
        pcall(function() comp:PutOnCustomEquipmentByID(resID) end)
        return true
    end
    return false
end
F.setSlotSkin = F.setMakeSkin

_G.setMakeSkin = function(applyIdx, itemId, applyEquipSlot)
    local char = F.getLocalChar()
    if not char then return end
    local comp = F.getAvatarComp2(char)
    if not comp then return end
    if F.setMakeSkinAtIndex(comp, applyIdx, itemId, applyEquipSlot) then
        pcall(function()
            if comp.OnRep_BodySlotStateChanged then comp:OnRep_BodySlotStateChanged() end
        end)
    end
end

function F.patchWearNetAvatar(comp, resID, slotName, noForceShow)
    if not comp or not slua.isValid(comp) or not resID or resID <= 0 or not slotName then return false end
    local ok = false
    pcall(function()
        local EAvatarSlotType = import("EAvatarSlotType")
        local ESyncOperation = import("ESyncOperation")
        local slot = EAvatarSlotType[slotName]
        if not slot then return end
        local sync = comp.GetSlotSyncData and comp:GetSlotSyncData(slot)
        if sync then
            sync.ItemID = resID
            if sync.FakeItemID ~= nil then sync.FakeItemID = resID end
            sync.OperationType = ESyncOperation.PutOn
            if comp.ChangeSlotSyncData then
                comp:ChangeSlotSyncData(sync)
                ok = true
            end
        end
        if not noForceShow and comp.SetAvatarVisibility then
            comp:SetAvatarVisibility(slot, true, true)
        end
    end)
    return ok
end

function F.patchHatNetAvatar(comp, hatRes)
    return F.patchWearNetAvatar(comp, hatRes, "EAvatarSlotType_HatEquipemtSlot")
end

function F.matchApplyWearItem(char, resID, slotID, label, opts)
    if not resID or resID <= 0 then return true end
    slotID = slotID or F.resToCustSlot(resID)
    if not slotID then return false end
    local comp = F.getAvatarComp2(char)
    if not comp then return false end
    opts = opts or {}
    opts.allowPutOn = true
    local ok = F.setMakeSkin(comp, resID, slotID, opts)
    return ok
end

function F.getDesiredMask()
    if MATCH_CONFIG.maskRes and tonumber(MATCH_CONFIG.maskRes) > 0 then
        return tonumber(MATCH_CONFIG.maskRes)
    end
    F.syncFaceCacheFromLobby()
    local m = F.cache().maskRes
    if m and tonumber(m) > 0 then return tonumber(m) end
    return tonumber(_G.AddOutfitLastLobbyMaskRes) or nil
end

function F.getDesiredGlass()
    if MATCH_CONFIG.glassRes and tonumber(MATCH_CONFIG.glassRes) > 0 then
        return tonumber(MATCH_CONFIG.glassRes)
    end
    F.syncFaceCacheFromLobby()
    local g = F.cache().glassRes
    if g and tonumber(g) > 0 then return tonumber(g) end
    return tonumber(_G.AddOutfitLastLobbyGlassRes) or nil
end

function F.matchApplyFaceWear(char)
    local maskRes = F.getDesiredMask()
    local glassRes = F.getDesiredGlass()
    if (not maskRes or maskRes <= 0) and (not glassRes or glassRes <= 0) then
        return true
    end
    char = char or F.getLocalChar()
    if not char then return false end
    local comp = F.getAvatarComp2(char)
    if not comp then return false end

    local ok = false
    pcall(function()
        local EAvatarSlotType = import("EAvatarSlotType")
        local ESyncOperation = import("ESyncOperation")
        local net = comp.NetAvatarData
        local applyData = net and net.SlotSyncData

        local function forceApplySlot(resID, slotID, slotNameStr)
            if not resID or resID <= 0 then return end
            
            local slotEnum = EAvatarSlotType and EAvatarSlotType[slotNameStr]
            local needRep = false

            if applyData and slua.isValid(applyData) then
                local found = false
                for i = 0, applyData:Num() - 1 do
                    local equipment = applyData:Get(i)
                    if equipment and equipment.SlotID == slotID then
                        found = true
                        local cur = tonumber(equipment.ItemId) or tonumber(equipment.ItemID) or 0
                        if cur ~= resID then
                            F.ensureSkinDownload(resID)
                            equipment.ItemId = resID
                            if equipment.ItemID ~= nil then equipment.ItemID = resID end
                            if equipment.FakeItemID ~= nil then equipment.FakeItemID = resID end
                            applyData:Set(i, equipment)
                            needRep = true
                        end
                        break
                    end
                end
                
                if not found then
                    F.ensureSkinDownload(resID)
                    local entry = import("AvatarSyncData")()
                    entry.SlotID = slotID
                    entry.ItemId = resID
                    entry.ItemID = resID
                    entry.FakeItemID = resID
                    entry.OperationType = ESyncOperation.PutOn
                    applyData:Add(entry)
                    needRep = true
                end
            end

            _G.FaceWearStateCache = _G.FaceWearStateCache or {}
            
            local cacheKey = tostring(comp) .. "_" .. tostring(slotID)

            if needRep or _G.FaceWearStateCache[cacheKey] ~= resID then
                
                if slotEnum then
                    if comp.CancelHideAvatarBySlot then comp:CancelHideAvatarBySlot(slotEnum) end
                    if comp.SetAvatarVisibility then comp:SetAvatarVisibility(slotEnum, true, true) end
                end
                if comp.PutOnCustomEquipmentByID then
                    comp:PutOnCustomEquipmentByID(resID)
                end

                _G.FaceWearStateCache[cacheKey] = resID
                ok = true 
            else

                if slotEnum and comp.CancelHideAvatarBySlot then 
                    comp:CancelHideAvatarBySlot(slotEnum) 
                end
            end
        end

        forceApplySlot(maskRes, F.CUST_SLOT.FaceEquipemtSlot, "EAvatarSlotType_FaceEquipemtSlot")
        
        forceApplySlot(glassRes, F.CUST_SLOT.GlassEquipemtSlot, "EAvatarSlotType_GlassEquipemtSlot")

        if ok and comp.OnRep_BodySlotStateChanged then
            comp:OnRep_BodySlotStateChanged()
        end
    end)
    return ok
end

function F.getDesiredWear(configKey, cacheResKey, globalKey, syncFn)
    local fixed = MATCH_CONFIG[configKey] and tonumber(MATCH_CONFIG[configKey])
    if fixed and fixed > 0 then return fixed end
    local persistKey = cacheResKey and cacheResKey:gsub("Res$", "")
    if persistKey and PERSIST.configSlots then
        local pr = tonumber(PERSIST.configSlots[persistKey])
        if pr and pr > 0 then return pr end
    end
    if syncFn then syncFn() end
    local v = F.cache()[cacheResKey]
    if v and tonumber(v) > 0 then return tonumber(v) end
    return tonumber(_G[globalKey]) or nil
end

    local GAME_HELMET_LEVEL = {
        [502001] = 1, [502004] = 1, [502002] = 2, [502005] = 2, [502003] = 3,
    }
    local GAME_BAG_LEVEL = {
        [501001] = 1, [501004] = 1, [501002] = 2, [501005] = 2, [501003] = 3,
    }
    local EQUIP_LEVEL_SETS = {}
    local _equipLevelByRes = {}

    function F.registerEquipLevelSet(catalog, lv1, lv2, lv3, slot)
        catalog = tonumber(catalog)
        if not catalog then return end
        local set = { catalog = catalog, lv1 = tonumber(lv1) or 0, lv2 = tonumber(lv2) or 0, lv3 = tonumber(lv3) or 0, slot = slot or "helmet" }
        EQUIP_LEVEL_SETS[catalog] = set
        for _, rid in ipairs({ catalog, set.lv1, set.lv2, set.lv3 }) do
            if rid and rid > 0 then _equipLevelByRes[rid] = set end
        end
    end

    local EQUIP_LEVEL_RANGES = {
        { base = 1502000000, slot = "helmet" },
        { base = 1501000000, slot = "bag"    },
    }

    function F.findEquipLevelRange(resID)
        resID = tonumber(resID)
        if not resID then return nil end
        for _, r in ipairs(EQUIP_LEVEL_RANGES) do
            if resID >= r.base and resID < r.base + 1000000 then return r end
        end
        return nil
    end

    function F.detectLevelFromPattern(resID)
        resID = tonumber(resID)
        if not resID then return nil, nil end
        local r = F.findEquipLevelRange(resID)
        if not r then return nil, nil end
        if resID < r.base + 1000 or resID >= r.base + 4000 then return nil, nil end
        local tail = resID - r.base
        local levelDigit = math.floor(tail / 1000)
        if levelDigit >= 1 and levelDigit <= 3 then
            return levelDigit, r.base + (tail - levelDigit * 1000)
        end
        return nil, nil
    end

    function F.buildPatternLevelSet(catalog)
        catalog = tonumber(catalog)
        if not catalog then return nil end
        local r = F.findEquipLevelRange(catalog)
        if not r then return nil end
        local tail = catalog - r.base
        if tail < 0 or tail >= 1000 then return nil end
        return { catalog = catalog, lv1 = catalog + 1000, lv2 = catalog + 2000, lv3 = catalog + 3000, slot = r.slot }
    end

    function F.getEquipLevelSet(resID)
        resID = tonumber(resID)
        if not resID then return nil end
        local set = _equipLevelByRes[resID]
        if set then return set end
        local level, catalog = F.detectLevelFromPattern(resID)
        if catalog then
            if EQUIP_LEVEL_SETS[catalog] then return EQUIP_LEVEL_SETS[catalog] end
            if level then return F.buildPatternLevelSet(catalog) end
        end
        local direct = F.buildPatternLevelSet(resID)
        if direct then
            _equipLevelByRes[resID] = direct
            if direct.lv1 > 0 then _equipLevelByRes[direct.lv1] = direct end
            if direct.lv2 > 0 then _equipLevelByRes[direct.lv2] = direct end
            if direct.lv3 > 0 then _equipLevelByRes[direct.lv3] = direct end
        end
        return direct
    end

    function F.normalizeEquipCatalogRes(resID)
        resID = tonumber(resID)
        if not resID or resID <= 0 then return 0 end
        local set = F.getEquipLevelSet(resID)
        if set then return set.catalog end
        return resID
    end

    function F.detectLevelFromEquipRes(resID)
        resID = tonumber(resID)
        if not resID then return nil end
        local set = F.getEquipLevelSet(resID)
        if set then
            if resID == set.lv1 then return 1
            elseif resID == set.lv2 then return 2
            elseif resID == set.lv3 then return 3 end
        end
        return F.detectLevelFromPattern(resID)
    end

    function F.mapEquipLevelSet(set, level)
        if not set then return 0 end
        level = tonumber(level) or 3
        if level == 1 then return set.lv1 or 0
        elseif level == 2 then return set.lv2 or 0 end
        return set.lv3 or 0
    end

    function F.mapEquipSkinRes(resID, level)
        resID, level = tonumber(resID), tonumber(level) or 3
        if not resID or resID <= 0 then return 0 end
        local catalogRes = F.normalizeEquipCatalogRes(resID)
        local set = F.getEquipLevelSet(catalogRes)
        if set then
            local mapped = F.mapEquipLevelSet(set, level)
            if mapped > 0 then return mapped end
        end
        local mapped = 0
        pcall(function()
            local itemMappingCfg = CDataTable.GetTableData("BackpackMapping", catalogRes)
            if itemMappingCfg then
                if level == 1 then mapped = tonumber(itemMappingCfg.SkinItemIDLv1) or 0
                elseif level == 2 then mapped = tonumber(itemMappingCfg.SkinItemIDLv2) or 0
                else mapped = tonumber(itemMappingCfg.SkinItemIDLv3) or 0 end
            end
        end)
        if mapped > 0 then return mapped end
        if F.isInjectedRes(catalogRes) then return catalogRes end
        return 0
    end

    function F.buildEquipSkinLists(resID)
        resID = F.normalizeEquipCatalogRes(resID)
        return { F.mapEquipSkinRes(resID, 1), F.mapEquipSkinRes(resID, 2), F.mapEquipSkinRes(resID, 3) }
    end

    function F.detectEquipLevelFromBaseId(baseId, catalogResID)
        baseId, catalogResID = tonumber(baseId), tonumber(catalogResID)
        if not baseId or baseId <= 0 then return nil end
        local level
        pcall(function()
            catalogResID = catalogResID and F.normalizeEquipCatalogRes(catalogResID) or catalogResID
            if catalogResID then
                local set = F.getEquipLevelSet(catalogResID)
                if set then
                    if baseId == set.lv1 then level = 1
                    elseif baseId == set.lv2 then level = 2
                    elseif baseId == set.lv3 then level = 3 end
                end
                if not level then
                    local m = CDataTable.GetTableData("BackpackMapping", catalogResID)
                    if m then
                        if tonumber(m.SkinItemIDLv1) == baseId then level = 1
                        elseif tonumber(m.SkinItemIDLv2) == baseId then level = 2
                        elseif tonumber(m.SkinItemIDLv3) == baseId then level = 3 end
                    end
                end
            end
            if not level then
                local patLevel, patCatalog = F.detectLevelFromPattern(baseId)
                if patLevel and (not catalogResID or patCatalog == catalogResID) then level = patLevel end
            end
            if not level then level = GAME_HELMET_LEVEL[baseId] or GAME_BAG_LEVEL[baseId] end
            if not level and baseId >= 1505000001 and baseId <= 1505000003 then level = baseId - 1505000000 end
            if not level then
                local BU = import("BackpackUtils")
                if BU and BU.GetEquipmentHelmetLevel then
                    local hl = BU.GetEquipmentHelmetLevel(baseId)
                    if hl and hl >= 1 and hl <= 3 then level = hl end
                end
                if not level and BU and BU.GetEquipmentBagLevel then
                    local bl = BU.GetEquipmentBagLevel(baseId)
                    if bl and bl >= 1 and bl <= 3 then level = bl end
                end
            end
        end)
        return level
    end

    function F.isBaseEquipItemId(itemId)
        itemId = tonumber(itemId)
        if not itemId or itemId <= 0 then return false end
        if GAME_HELMET_LEVEL[itemId] or GAME_BAG_LEVEL[itemId] then return true end
        if itemId >= 1505000001 and itemId <= 1505000100 then return true end
        if itemId >= 1501000000 and itemId < 1502000000 then return true end
        if itemId >= 502001 and itemId <= 502999 then return true end
        if itemId >= 501001 and itemId <= 501999 then return true end
        return false
    end

    function F.resolveMatchEquipSkin(catalogResID, baseItemID)
        catalogResID = F.normalizeEquipCatalogRes(catalogResID)
        if not catalogResID or catalogResID <= 0 then return 0 end
        local level = F.detectEquipLevelFromBaseId(baseItemID, catalogResID) or 3
        return F.mapEquipSkinRes(catalogResID, level)
    end

    function F.getCharEquipLevel(char, slotID)
        local found = nil
        pcall(function()
            local comp = char and char.CharacterAvatarComp2_BP
            if not slua.isValid(comp) then return end
            local NetAvatarData = slua.IndexReference(comp, "NetAvatarData")
            if not NetAvatarData then return end
            local TempSlotSyncData = slua.IndexReference(NetAvatarData, "SlotSyncData")
            if not TempSlotSyncData then return end
            local n = TempSlotSyncData:Num()
            for i = 0, n - 1 do
                local AvatarSynData = TempSlotSyncData:Get(i)
                if AvatarSynData and AvatarSynData.SlotID == slotID and AvatarSynData.ItemID and AvatarSynData.ItemID > 0 then
                    found = AvatarSynData.ItemID
                    return
                end
            end
        end)
        return found
    end

    function F.isWearingEquip(char, slot)
        local slotID = (slot == "helmet") and 9 or (slot == "bag") and 8 or nil
        if not slotID then return false end
        local itemID = F.getCharEquipLevel(char, slotID)
        if itemID and itemID > 0 then return true end
        local wearing = false
        pcall(function()
            local pc = F.getPC()
            if not pc or not slua.isValid(pc) then return end
            if pc.PlayerState and pc.PlayerState.MetroPlayerStateAvatarFeature then
                local psEquip = pc.PlayerState.MetroPlayerStateAvatarFeature.EquipmentAvatarData
                if psEquip then
                    if slot == "helmet" and psEquip.HelmetAvatar and psEquip.HelmetAvatar > 0 then wearing = true
                    elseif slot == "bag" and psEquip.BagAvatar and psEquip.BagAvatar > 0 then wearing = true end
                end
            end
        end)
        return wearing
    end

    local EQUIP_APPLY = { lastBagWrite = 0, lastHelmetWrite = 0 }

function F.levelSkinID(baseSkin, level)
    level = tonumber(level) or 1
    if level < 1 then level = 1 end
    local mapped = 0
    pcall(function()
        local t = CDataTable.GetTableData("BackpackMapping", baseSkin)
        if t then
            if level <= 1 then mapped = tonumber(t.SkinItemIDLv1) or 0
            elseif level == 2 then mapped = tonumber(t.SkinItemIDLv2) or 0
            else mapped = tonumber(t.SkinItemIDLv3) or 0 end
        end
    end)
    if mapped > 0 then return mapped end
    return baseSkin + (level - 1) * 1000
end

function F.applyEquipSkinToComp(comp, bagRes, helmetRes)
    local applied, found = false, false
    pcall(function()
        local EAvatarSlotType = import("EAvatarSlotType")
        local BackpackUtils = import("BackpackUtils")
        local function doSlot(slotEnum, res, levelFn, lastKey)
            res = tonumber(res) or 0
            if res <= 0 or not slotEnum then return end
            local sync = comp.GetSlotSyncData and comp:GetSlotSyncData(slotEnum)
            if not sync then return end
            local cur = tonumber(sync.ItemID) or 0
            local addID = tonumber(sync.AdditionalItemID) or 0
            if cur <= 0 and addID <= 0 then return end
            found = true
            local lvl = 1
            pcall(function()
                if levelFn then lvl = levelFn(addID > 0 and addID or cur) or 1 end
            end)
            if lvl < 1 then lvl = 1 end
            local target = F.levelSkinID(res, lvl)
            if target > 0 and cur ~= target then
                sync.ItemID = target
                comp:ChangeSlotSyncData(sync)
                applied = true
                EQUIP_APPLY[lastKey] = target
            end
        end
        doSlot(EAvatarSlotType.EAvatarSlotType_BackpackEquipemtSlot, bagRes,
               BackpackUtils.GetEquipmentBagLevel, "lastBagWrite")
        doSlot(EAvatarSlotType.EAvatarSlotType_HelmetEquipemtSlot, helmetRes,
               BackpackUtils.GetEquipmentHelmetLevel, "lastHelmetWrite")
    end)
    return applied, found
end

function F.matchApplyEquipmentSkin(char, bagRes, helmetRes)
    bagRes = tonumber(bagRes) or 0
    helmetRes = tonumber(helmetRes) or 0
    if bagRes <= 0 and helmetRes <= 0 then return true end
    local comp = char.CharacterAvatarComp2_BP
    if not slua.isValid(comp) then return false end

    local applied, found = F.applyEquipSkinToComp(comp, bagRes, helmetRes)

    if applied then
        pcall(function()
            if comp.OnRep_BodySlotStateChanged then comp:OnRep_BodySlotStateChanged() end
        end)
        return true
    end
    return found
end

function F.hookEquipmentRectify()
    _G.AddOutfitEquipRectifyFn = function(self)
        pcall(function()
            if self.IsLobbyActor and self:IsLobbyActor() then return end
            if not (self.IsSelf and self:IsSelf()) then return end
            local bagRes = F.getDesiredWear("bagRes", "bagRes", "AddOutfitLastLobbyBagRes", F.syncBodyCacheFromLobby)
            local helmetRes = F.getDesiredWear("helmetRes", "helmetRes", "AddOutfitLastLobbyHelmetRes", F.syncBodyCacheFromLobby)
            if (tonumber(bagRes) or 0) <= 0 and (tonumber(helmetRes) or 0) <= 0 then return end
            F.applyEquipSkinToComp(self, bagRes, helmetRes)
        end)
    end
    pcall(function()
        local MCAC = require("GameLua.Mod.TPlan.Component.MetroCharacterAvatarComponent")
        if MCAC._AddOutfitRectifyHooked then return end
        MCAC._AddOutfitRectifyHooked = true
        local o = MCAC.ProcessClientAvatarRectify
        MCAC.ProcessClientAvatarRectify = function(self)
            o(self)
            if _G.AddOutfitEquipRectifyFn then _G.AddOutfitEquipRectifyFn(self) end
        end
    end)
end

function F.hookBackpackValid()
    if _G.DEV_WARDROBE_BP_HOOKED then return end
    _G.DEV_WARDROBE_BP_HOOKED = true
    pcall(function()
        local BU = import("BackpackUtils")
        if BU and BU.GetBPIDByResID then
            local orig = BU.GetBPIDByResID
            BU.GetBPIDByResID = function(resID)
                resID = tonumber(resID)
                if resID and F.isInjectedRes(resID) then
                    local bp = orig(resID)
                    if bp and bp > 0 then return bp end
                    return resID
                end
                return orig(resID)
            end
        end
    end)
    pcall(function()
        local AU = import("AvatarUtils")
        if AU and AU.GetBPIDByResID then
            local orig = AU.GetBPIDByResID
            AU.GetBPIDByResID = function(resID, ...)
                resID = tonumber(resID)
                if resID and F.isInjectedRes(resID) then
                    local bp = orig(resID, ...)
                    if bp and bp > 0 then return bp end
                    return resID
                end
                return orig(resID, ...)
            end
        end
    end)
end

    function F.hookEquipMapping()
        pcall(function()
            if DataMgr and not DataMgr._lava_equip_map_hooked then
                DataMgr._lava_equip_map_hooked = true
                local orig = DataMgr.GetEquipmentItemIDByResID
                DataMgr.GetEquipmentItemIDByResID = function(level, itemResID)
                    
                    if not _G.LexusConfig.ModSkin then
                        if orig then return orig(level, itemResID) end
                        return 0
                    end

                    level, itemResID = tonumber(level) or 3, tonumber(itemResID)
                    local catalogRes = F.normalizeEquipCatalogRes(itemResID)
                    local r = orig(level, catalogRes)
                    if r and r > 0 then return r end
                    
                    if F.isInjectedIns(itemResID) then
                        local resID = R.insToRes[itemResID]
                        if resID then return F.levelSkinID(resID, level) end
                    end
                    if F.isInjectedRes(itemResID) then
                        return F.levelSkinID(itemResID, level)
                    end
                    return r or 0
                end
            end
        end)
        pcall(function()
            local CAC = require("GameLua.Mod.Library.GamePlay.Avatar.Component.CharacterAvatarComponent")
            if CAC._lava_equip_skin_hooked then return end
            CAC._lava_equip_skin_hooked = true
            local orig3 = CAC.GetEquipmentSkinItemID
            CAC.GetEquipmentSkinItemID = function(self, InItemID)
                if self.IsSelf and not self:IsSelf() then return orig3(self, InItemID) end

                if not _G.LexusConfig.ModSkin then return orig3(self, InItemID) end

                local cch = F.cache()
                InItemID = tonumber(InItemID) or 0

                local function tryGetSkin(catalogRes)
                    if not catalogRes or catalogRes <= 0 then return 0 end
                    catalogRes = F.normalizeEquipCatalogRes(catalogRes)
                    local skin = F.resolveMatchEquipSkin(catalogRes, InItemID)
                    if skin > 0 then return skin end
                    for lvl = 1, 3 do
                        local s = F.mapEquipSkinRes(catalogRes, lvl)
                        if s > 0 then return s end
                    end
                    return 0
                end

                local origResult = orig3(self, InItemID)
                if origResult and origResult > 0 and origResult ~= InItemID then return origResult end

                local isHelmetQuery = GAME_HELMET_LEVEL[InItemID] ~= nil or (InItemID >= 502001 and InItemID <= 502999)
                local isBagQuery = GAME_BAG_LEVEL[InItemID] ~= nil or (InItemID >= 501001 and InItemID <= 501999)
                local char = F.getLocalChar()

                if isHelmetQuery and cch.helmetRes and cch.helmetRes > 0 then
                    if char and F.isWearingEquip(char, "helmet") then
                        local skin = tryGetSkin(cch.helmetRes)
                        if skin > 0 then return skin end
                    end
                end
                if isBagQuery and cch.bagRes and cch.bagRes > 0 then
                    if char and F.isWearingEquip(char, "bag") then
                        local skin = tryGetSkin(cch.bagRes)
                        if skin > 0 then return skin end
                    end
                end
                return origResult
            end
            
            local origEquipFinish = CAC.OnAvatarEquipFinish
            CAC.OnAvatarEquipFinish = function(self, slotType, isEquipped, itemID)
                if origEquipFinish then origEquipFinish(self, slotType, isEquipped, itemID) end
                if not isEquipped then return end
                if not self.IsSelf or not self:IsSelf() then return end
                
                if not _G.LexusConfig.ModSkin then return end 

                pcall(function()
                    if self.IsLobbyActor and self:IsLobbyActor() then return end
                    local EAvatarSlotType = import("EAvatarSlotType")
                    local cch = F.cache()
                    local isHelmet = slotType == EAvatarSlotType.EAvatarSlotType_HelmetEquipemtSlot
                    local isBag = slotType == EAvatarSlotType.EAvatarSlotType_BackpackEquipemtSlot
                    if (isHelmet and cch.helmetRes and cch.helmetRes > 0)
                        or (isBag and cch.bagRes and cch.bagRes > 0) then
                        local owner = self.GetOwner and self:GetOwner()
                        if owner and slua.isValid(owner) and owner.AddGameTimer then
                            owner:AddGameTimer(0.25, false, function()
                                if slua.isValid(owner) then F.matchApplyEquipSkins(owner) end
                            end)
                        end
                    end
                    F.applyMatchEquipAvatarToController()
                end)
            end
        end)
    end

function F.applyAirborneSlots(char, forceInAir)
    local comp = F.getAvatarComp2(char)
    if not comp or not slua.isValid(comp) then return false end
    pcall(function() F.syncAirborneToDataMgr() end)
    local inAir = forceInAir == true or F.isCharacterAirborne(char)
    local any = false
    local paraRes = F.getDesiredParachuteRes()
    if paraRes and paraRes > 0 then
        any = true
        if not F.isResourcesReady(paraRes) then F.requestResourceDownload(paraRes) end
        F.setMakeSkin(comp, paraRes, F.CUST_SLOT.ParachuteEquipemtSlot, { inAir = inAir })
    end
    local gliderRes = F.getDesiredGliderRes()
    if gliderRes and gliderRes > 0 then
        any = true
        if not F.isResourcesReady(gliderRes) then F.requestResourceDownload(gliderRes) end
        F.setMakeSkin(comp, gliderRes, F.CUST_SLOT.GlideEquipemtSlot, { inAir = inAir })
    end
    return any
end

function F.matchApplyBodyWear(char)
    local pieces = {}
    if not F.getDesiredOutfit() then
        pieces[#pieces + 1] = {
            F.getDesiredWear("tshirtRes", "tshirtRes", "AddOutfitLastLobbyTshirtRes", F.syncBodyCacheFromLobby),
            F.CUST_SLOT.ClothesEquipemtSlot, "تيشرت",
        }
    end
    pieces[#pieces + 1] = { F.getDesiredWear("pantsRes", "pantsRes", "AddOutfitLastLobbyPantsRes", F.syncBodyCacheFromLobby), F.CUST_SLOT.PantsEquipemtSlot, "سروال" }
    pieces[#pieces + 1] = { F.getDesiredWear("shoesRes", "shoesRes", "AddOutfitLastLobbyShoesRes", F.syncBodyCacheFromLobby), F.CUST_SLOT.ShoesEquipemtSlot, "حذاء" }
    pieces[#pieces + 1] = { F.getDesiredWear("glovesRes", "glovesRes", "AddOutfitLastLobbyGlovesRes", F.syncBodyCacheFromLobby), F.CUST_SLOT.HandEffectEquipemtSlot, "قفازات" }
    local any, okAll = false, true
    for _, p in ipairs(pieces) do
        local res, slot, label = p[1], p[2], p[3]
        if res and res > 0 then
            any = true
            okAll = F.matchApplyWearItem(char, res, slot, label) and okAll
        end
    end
    local anyAir = F.applyAirborneSlots(char, false)
    if anyAir then any = true end
    local bagRes = F.getDesiredWear("bagRes", "bagRes", "AddOutfitLastLobbyBagRes", F.syncBodyCacheFromLobby)
    local helmetRes = F.getDesiredWear("helmetRes", "helmetRes", "AddOutfitLastLobbyHelmetRes", F.syncBodyCacheFromLobby)
    if (tonumber(bagRes) or 0) > 0 or (tonumber(helmetRes) or 0) > 0 then
        any = true
        okAll = F.matchApplyEquipmentSkin(char, bagRes, helmetRes) and okAll
    end
    return not any or okAll
end

function F.matchApplyAllSlots(char)
    if not char then return false end
    F.syncGlobalWearSkins()
    local comp = F.getAvatarComp2(char)
    if not comp then return false end

    local entries = {}
    local function add(skin, slot)
        skin = tonumber(skin)
        if skin and skin > 0 and slot then entries[#entries + 1] = { skin, slot } end
    end
    add(_G.HatSkin, F.CUST_SLOT.HatEquipemtSlot)
    add(_G.SuitSkin, F.CUST_SLOT.ClothesEquipemtSlot)
    add(_G.PantsSkin, F.CUST_SLOT.PantsEquipemtSlot)
    add(_G.ShoesSkin, F.CUST_SLOT.ShoesEquipemtSlot)
    add(_G.GlovesSkin, F.CUST_SLOT.HandEffectEquipemtSlot)
    add(_G.MaskSkin, F.CUST_SLOT.FaceEquipemtSlot)
    add(_G.GlassSkin, F.CUST_SLOT.GlassEquipemtSlot)

    local ok = false
    if #entries > 0 then
        ok = F.applySlotSkinBatch(comp, entries, { forceRep = true })
        if not ok then
            for _, e in ipairs(entries) do
                if F.setMakeSkin(comp, e[1], e[2], { allowPutOn = true }) then ok = true end
            end
        end
    end

    F.applyAirborneSlots(char, false)

    local bagRes = F.getDesiredWear("bagRes", "bagRes", "AddOutfitLastLobbyBagRes", F.syncBodyCacheFromLobby)
    local helmetRes = F.getDesiredWear("helmetRes", "helmetRes", "AddOutfitLastLobbyHelmetRes", F.syncBodyCacheFromLobby)
    if (tonumber(bagRes) or 0) > 0 or (tonumber(helmetRes) or 0) > 0 then
        ok = F.matchApplyEquipmentSkin(char, bagRes, helmetRes) or ok
    end

    return ok or #entries == 0
end

function F.matchApplyHat(char)
    local hatRes = tonumber(F.getDesiredHat())
    if not hatRes or hatRes <= 0 then return true end
    char = char or F.getLocalChar()
    if not char then return false end
    local comp = F.getAvatarComp2(char)
    if not comp then return false end
    local slotID = F.CUST_SLOT.HatEquipemtSlot
    local ok = false
    pcall(function()
        local net = comp.NetAvatarData
        if not net then return end
        local applyData = net.SlotSyncData
        if not applyData or not slua.isValid(applyData) then return end
        local found = false
        for i = 0, applyData:Num() - 1 do
            local equipment = applyData:Get(i)
            if equipment and equipment.SlotID == slotID then
                found = true
                local cur = tonumber(equipment.ItemId) or tonumber(equipment.ItemID) or 0
                if cur ~= hatRes then
                    F.ensureSkinDownload(hatRes)
                    equipment.ItemId = hatRes
                    if equipment.ItemID ~= nil then equipment.ItemID = hatRes end
                    if equipment.FakeItemID ~= nil then equipment.FakeItemID = hatRes end
                    applyData:Set(i, equipment)
                end
                ok = true
                break
            end
        end
        if not found then
            F.ensureSkinDownload(hatRes)
            local ESyncOperation = import("ESyncOperation")
            local entry = import("AvatarSyncData")()
            entry.SlotID = slotID
            entry.ItemId = hatRes
            entry.ItemID = hatRes
            entry.FakeItemID = hatRes
            entry.OperationType = ESyncOperation.PutOn
            applyData:Add(entry)
            ok = true
        end
        
    end)
    return ok
end

local _avatarItemsRegistered = false

function F.getDesiredWeaponSkins()
    if PERF.desiredSkins then return PERF.desiredSkins end
    F.syncWeaponCacheFromLobby()
    local out, seen = {}, {}
    local function add(res)
        res = tonumber(res)
        if res and res > 0 and not seen[res] then seen[res] = true; out[#out+1] = res end
    end
    for wid, w in pairs(F.cache().weapons) do
        if wid ~= MELEE_ID and w.resID then add(w.resID) end
    end
    if MATCH_CONFIG.weaponSkins then
        for _, res in pairs(MATCH_CONFIG.weaponSkins) do add(res) end
    end
    PERF.desiredSkins = out
    return out
end

function F._cacheSkinTarget(weaponResID, skin)
    if skin and skin > 0 then PERF.skinTarget[weaponResID] = skin else PERF.skinTarget[weaponResID] = 0 end
    return skin
end

local GUN_MASTER_SYN_SLOT = 7

function F.findSkinSlotInSynData(weapon)
    if not slua.isValid(weapon) then return GUN_MASTER_SYN_SLOT, 0 end
    local arr = weapon.synData
    if not arr or not slua.isValid(arr) then return GUN_MASTER_SYN_SLOT, 0 end
    local count = 0
    pcall(function() count = arr:Num() end)
    for i = 0, math.min(count - 1, 15) do
        local ok2, att = pcall(function() return arr:Get(i) end)
        if ok2 and att then
            local ok3, defRef = pcall(slua.IndexReference, att, "defineID")
            if ok3 and defRef then
                local tid = 0
                pcall(function() tid = tonumber(defRef.TypeSpecificID) or 0 end)
                if tid >= 1000000 then
                    return i, tid
                end
            end
        end
    end
    return GUN_MASTER_SYN_SLOT, 0
end

function F.resolveWeaponTypeID(weaponResID)
    weaponResID = tonumber(weaponResID) or 0
    if weaponResID <= 0 then return 0 end
    local found = 0
    pcall(function()
        local wc = CDataTable.GetTableData("WeaponConfig", weaponResID)
        if wc then found = tonumber(wc.WeaponID or wc.WeaponId or wc.weaponID or 0) end
    end)
    if found > 0 then return found end
    pcall(function()
        local ic = CDataTable.GetTableData("Item", weaponResID)
        if ic then found = tonumber(ic.WeaponID or ic.weaponId or 0) end
    end)
    return found > 0 and found or weaponResID
end

function F.findTargetSkinForWeaponRes(weaponResID)
    weaponResID = tonumber(weaponResID) or 0
    if weaponResID <= 0 then return nil end
    local cached = PERF.skinTarget[weaponResID]
    if cached ~= nil then return cached == 0 and nil or cached end

    local memSkin = F.getMatchWeaponSkin(weaponResID)
    if memSkin then return F._cacheSkinTarget(weaponResID, memSkin) end
    local typeID = F.resolveWeaponTypeID(weaponResID)
    if typeID > 0 and typeID ~= weaponResID then
        memSkin = F.getMatchWeaponSkin(typeID)
        if memSkin then return F._cacheSkinTarget(weaponResID, memSkin) end
    end

    if MATCH_CONFIG.weaponSkins and MATCH_CONFIG.weaponSkins[weaponResID] then
        local fixed = tonumber(MATCH_CONFIG.weaponSkins[weaponResID])
        if fixed and fixed > 0 then return F._cacheSkinTarget(weaponResID, fixed) end
    end

    for _, skinRes in ipairs(F.getDesiredWeaponSkins()) do
        local wid = F.weaponIdFromSkin(skinRes)
        if wid and tonumber(wid) == weaponResID then return F._cacheSkinTarget(weaponResID, skinRes) end
    end

    local typeID = F.resolveWeaponTypeID(weaponResID)
    if typeID > 0 and typeID ~= weaponResID then
        if MATCH_CONFIG.weaponSkins and MATCH_CONFIG.weaponSkins[typeID] then
            local fixed = tonumber(MATCH_CONFIG.weaponSkins[typeID])
            if fixed and fixed > 0 then return F._cacheSkinTarget(weaponResID, fixed) end
        end
        for _, skinRes in ipairs(F.getDesiredWeaponSkins()) do
            local wid = F.weaponIdFromSkin(skinRes)
            if wid and tonumber(wid) == typeID then return F._cacheSkinTarget(weaponResID, skinRes) end
        end
    end

    local avatarMatch = nil
    pcall(function()
        local AU = import("AvatarUtils")
        local weaponBase = AU.GetWeaponAvatarParentID(AU.GetBPIDByResID(weaponResID), false)
        if not weaponBase or weaponBase <= 0 then return end
        for _, skinRes in ipairs(F.getDesiredWeaponSkins()) do
            local skinBase = AU.GetWeaponAvatarParentID(AU.GetBPIDByResID(skinRes), false)
            if skinBase and skinBase > 0 and skinBase == weaponBase then
                avatarMatch = skinRes
                return
            end
        end
    end)
    if avatarMatch then return F._cacheSkinTarget(weaponResID, avatarMatch) end

    local c = F.cfg(weaponResID)
    local st = F.subType(c)
    if st and GUN_SUB[st] and MATCH_CONFIG.weaponSkins then
        for _, skinRes in pairs(MATCH_CONFIG.weaponSkins) do
            local skinWid = F.weaponIdFromSkin(skinRes)
            if skinWid then
                local sc = F.cfg(tonumber(skinWid))
                if sc and F.subType(sc) == st then return F._cacheSkinTarget(weaponResID, skinRes) end
            end
            local sc = F.cfg(skinRes)
            if sc and GUN_SUB[F.subType(sc)] and F.subType(sc) == st then return F._cacheSkinTarget(weaponResID, skinRes) end
        end
    end

    PERF.skinTarget[weaponResID] = 0
    return nil
end

function F.getSynMasterSkinID(weapon)
    if not slua.isValid(weapon) then return 0 end
    local id = 0
    pcall(function()
        local slot, tid = F.findSkinSlotInSynData(weapon)
        id = tid
        if id == 0 then
            local arr = weapon.synData
            if not arr or not slua.isValid(arr) then return end
            local att = arr:Get(GUN_MASTER_SYN_SLOT)
            if not att then return end
            id = slua.IndexReference(att, "defineID").TypeSpecificID or 0
        end
    end)
    return id
end

_G.AddOutfitSkinIdMappings = _G.AddOutfitSkinIdMappings or {}
_G.AddOutfitLastAppliedSkin = _G.AddOutfitLastAppliedSkin or {}

function F.buildSkinMappings()
    if not PERF.mappingsDirty then return end
    F.syncWeaponCacheFromLobby()
    PERF.mappingsDirty = false
    local m = _G.AddOutfitSkinIdMappings
    for k in pairs(m) do m[k] = nil end
    for wid, w in pairs(F.cache().weapons) do
        wid = tonumber(wid)
        if wid and w.resID and w.resID > 0 then
            m[wid] = { tonumber(w.resID) }
        end
    end
    if MATCH_CONFIG.weaponSkins then
        for weaponKey, skinRes in pairs(MATCH_CONFIG.weaponSkins) do
            weaponKey = tonumber(weaponKey)
            skinRes = tonumber(skinRes)
            if weaponKey and skinRes and skinRes > 0 and not m[weaponKey] then
                m[weaponKey] = { skinRes }
            end
        end
    end
end

function F.get_skin_id(currentGunId, maxIt)
    currentGunId = tonumber(currentGunId) or 0
    maxIt = tonumber(maxIt) or 0
    if currentGunId <= 0 and maxIt <= 0 then return 0 end
    F.buildSkinMappings()
    if maxIt > 0 then
        local fromMem = F.getMatchWeaponSkin(maxIt)
        if fromMem then return fromMem end
    end
    local fromMem2 = F.getMatchWeaponSkin(F.resolveWeaponTypeID(currentGunId))
    if fromMem2 then return fromMem2 end
    local m = _G.AddOutfitSkinIdMappings
    if maxIt > 0 and m[maxIt] and m[maxIt][1] then return tonumber(m[maxIt][1]) end
    local list = m[currentGunId]
    if list and list[1] then return tonumber(list[1]) end
    local typeId = F.resolveWeaponTypeID(currentGunId)
    if typeId > 0 and m[typeId] and m[typeId][1] then return tonumber(m[typeId][1]) end
    local target = F.findTargetSkinForWeaponRes(maxIt > 0 and maxIt or currentGunId)
    if target then return target end
    return currentGunId
end

function F.applySkinToWeaponRef(CurWeapon)
    
    if not _G.LexusConfig.ModSkin then return false end
    
    if not slua.isValid(CurWeapon) then return false end
    local AttachmentArray = CurWeapon.synData
    if not AttachmentArray or not slua.isValid(AttachmentArray) then return false end

    local AttachmentData = AttachmentArray:Get(GUN_MASTER_SYN_SLOT)
    if not AttachmentData then return false end

    local current_gunid = 0
    pcall(function() current_gunid = slua.IndexReference(AttachmentData, "defineID").TypeSpecificID or 0 end)
    if not current_gunid or current_gunid <= 0 then return false end

    local MaxIt = 0
    pcall(function()
        if CurWeapon.GetWeaponID then MaxIt = CurWeapon:GetWeaponID() end
        if MaxIt <= 0 then MaxIt = CurWeapon:GetItemDefineID().TypeSpecificID end
    end)
    MaxIt = tonumber(MaxIt) or 0
    local tmp_id = F.get_skin_id(current_gunid, MaxIt)
    tmp_id = tonumber(tmp_id) or 0
    if tmp_id <= 0 or MaxIt <= 0 then return false end
    
    local changedAny = false

    local wac = CurWeapon.WeaponAvatarComponent
    local currentVisualID = 0
    if slua.isValid(wac) then currentVisualID = wac.CachedLoadedID or 0 end

    if currentVisualID ~= tmp_id then
        changedAny = true
        pcall(function()
            local defRef = slua.IndexReference(AttachmentData, "defineID")
            defRef.TypeSpecificID = tmp_id
            local c0 = F.cfg(tmp_id)
            if c0 and c0.ItemType and defRef.Type ~= nil then defRef.Type = c0.ItemType end
            AttachmentData.operationType = 0
            AttachmentArray:Set(GUN_MASTER_SYN_SLOT, AttachmentData)
        end)
    end

    if _G.LexusConfig.SkinAttachment and tmp_id >= 1000000 then
        local dynamicAttachMap = nil
        pcall(function() dynamicAttachMap = F.getDynamicAttachmentSkinMap(tmp_id) end)
        local attachSkinConfig = (_G.VIP_Attachments and _G.VIP_Attachments[tmp_id]) or nil
        local baseAttachMap = _G.BaseAttachToIndex

        if dynamicAttachMap or attachSkinConfig then
            
            for AttachIdx = 0, 9 do
                if AttachIdx ~= 7 then 
                    pcall(function()
                        local attachData = AttachmentArray:Get(AttachIdx)
                        if attachData then
                            local defineIDRef = slua.IndexReference(attachData, "defineID")
                            if defineIDRef then
                                local attachmentId = defineIDRef.TypeSpecificID
                                if attachmentId and attachmentId > 0 then
                                    local baseAttId = attachmentId
                                    if baseAttId > 1000000 then
                                        local strId = tostring(baseAttId)
                                        if #strId >= 9 then baseAttId = tonumber(string.sub(strId, 2, 7)) or baseAttId end
                                    end

                                    local targetAttachId = 0
                                    if dynamicAttachMap then
                                        targetAttachId = dynamicAttachMap[baseAttId] or 0
                                    end
                                    if (not targetAttachId or targetAttachId <= 0) and attachSkinConfig and baseAttachMap then
                                        local mapIndex = baseAttachMap[baseAttId]
                                        if mapIndex then
                                            targetAttachId = attachSkinConfig[mapIndex] or 0
                                        end
                                    end

                                    if targetAttachId and targetAttachId > 0 and targetAttachId ~= attachmentId then
                                        defineIDRef.TypeSpecificID = targetAttachId
                                        attachData.defineID = defineIDRef
                                        AttachmentArray:Set(AttachIdx, attachData)
                                        changedAny = true

                                        if slua.isValid(wac) then
                                            if wac.ClearMeshPathCacheBySlot then wac:ClearMeshPathCacheBySlot(AttachIdx) end
                                            if wac.ClearMeshBySlot then wac:ClearMeshBySlot(AttachIdx, true, true) end
                                        end
                                    end
                                end
                            end
                        end
                    end)
                end
            end
        end
    end

    if tmp_id > 1000000 and MaxIt > 0 then
        _G.AddOutfitLastAppliedSkin = _G.AddOutfitLastAppliedSkin or {}
        _G.AddOutfitLastAppliedSkin[MaxIt] = tmp_id
    end

    if changedAny then
        pcall(function()
            if slua.isValid(wac) then
                
                if currentVisualID ~= tmp_id then
                    if wac.ClearMeshPathCacheBySlot then wac:ClearMeshPathCacheBySlot(0) end
                    if wac.ClearMeshBySlot then wac:ClearMeshBySlot(0, true, true) end
                end
                
                if CurWeapon.DelayHandleAvatarMeshChanged then
                    CurWeapon:DelayHandleAvatarMeshChanged()
                end
                if wac.ReloadAllEquippedAvatar then
                    wac:ReloadAllEquippedAvatar(1) 
                end
            end
        end)
        _G.AddOutfitLastAppliedSkin[MaxIt] = tmp_id
        return true
    end
    
    return false
end

function _G.equip_weapon_avatar(uCharacter)
    if not uCharacter or not slua.isValid(uCharacter) then return false end
    F.buildSkinMappings()
    local WeaponManager = uCharacter:GetWeaponManager()
    if not WeaponManager or not slua.isValid(WeaponManager) then return false end
    local uWeaponList = WeaponManager:GetAllInventoryWeaponList(false)
    if not uWeaponList or not slua.isValid(uWeaponList) then return false end

    local appliedAny = false
    for i = 0, uWeaponList:Num() - 1 do
        local CurWeapon = uWeaponList:Get(i)
        if slua.isValid(CurWeapon) and F.applySkinToWeaponRef(CurWeapon) then
            appliedAny = true
        end
    end
    return appliedAny
end

function F.equipWeaponAvatarSynData(char)
    return _G.equip_weapon_avatar(char)
end

F.applySkinToWeapon = F.applySkinToWeaponRef

function F.registerWeaponAvatarItems(char)
    local pc = char.GetPlayerControllerSafety and char:GetPlayerControllerSafety()
    if not slua.isValid(pc) then return false end
    local AU = import("AvatarUtils")
    local BU = import("BackpackUtils")
    local addedCount = 0

    for _, resID in ipairs(F.getDesiredWeaponSkins()) do
        local doneDirect = false
        pcall(function()
            if pc.AddWeaponAvatarItem then
                pc:AddWeaponAvatarItem(tonumber(resID))
                doneDirect = true
                addedCount = addedCount + 1
            end
        end)
        if not doneDirect then
            pcall(function()
                local skinBPID = BU.GetBPIDByResID(tonumber(resID))
                local arr = slua.Array(UEnums.EPropertyClass.Int)
                local parents = AU.GetWeaponAvatarParentIDList(skinBPID, arr, false)
                if parents and parents.Num and parents:Num() > 0 and pc.WeaponAvatarItemList then
                    for _, parentID in pairs(parents) do
                        pc.WeaponAvatarItemList:Add(parentID, skinBPID)
                    end
                    addedCount = addedCount + 1
                end
            end)
        end
    end

    if addedCount == 0 then return false end

    pcall(function() if pc.InitWeaponAvatarItems then pc:InitWeaponAvatarItems() end end)
    pcall(function() if pc.OnWeaponAvatarUpdate then pc:OnWeaponAvatarUpdate() end end)
    return true
end

function F.reloadCurrentWeaponAvatar(char)
    pcall(function()
        local weapon = char.GetCurrentWeapon and char:GetCurrentWeapon()
        if not slua.isValid(weapon) then return end
        local wac = weapon.WeaponAvatarComponent
        if slua.isValid(wac) then
            local ES = import("EWeaponAttachmentSocketType")
            pcall(function() wac:ClearMeshPathCacheBySlot(ES.MasterGun) end)
            pcall(function() wac:ClearMeshBySlot(ES.MasterGun, true, true) end)
        end
        if weapon.DelayHandleAvatarMeshChanged then
            weapon:DelayHandleAvatarMeshChanged()
        elseif slua.isValid(wac) and wac.ReloadAllEquippedAvatar then
            local ESlotDescDiff = import("ESlotDescDiff")
            wac:ReloadAllEquippedAvatar(ESlotDescDiff.MeshDiff)
        end
    end)
end

local _weaponDiagDone = false
local _weaponApplied = false
local _lastWeaponResID = 0
local _weaponSpawnHooked = false

function F.onWeaponLuaInit(_, _, weapon)
    
    if not _G.LexusConfig.ModSkin then return end
    
    if not weapon or not slua.isValid(weapon) then return end
    local char = F.getLocalChar()
    if not char then return end
    local owner = nil
    pcall(function()
        if weapon.GetOwnerPawn then owner = weapon:GetOwnerPawn() end
    end)
    if not slua.isValid(owner) or owner ~= char then return end
    pcall(function()
        char:AddGameTimer(0.15, false, function()
            local c = F.getLocalChar()
            if c and slua.isValid(weapon) then
                F.applySkinToWeapon(weapon)
                _weaponApplied = false
            end
        end)
    end)
end

function F.hookWeaponSpawn()
    if _weaponSpawnHooked then return end
    pcall(function()
        if EventSystem and EventSystem.registEvent and EVENTTYPE_PLAYEREVENT_WEAPON and EVENTID_PLAYEREVENT_WEAPON_LUA_INIT then
            EventSystem:registEvent(EVENTTYPE_PLAYEREVENT_WEAPON, EVENTID_PLAYEREVENT_WEAPON_LUA_INIT, onWeaponLuaInit)
            _weaponSpawnHooked = true
        end
    end)
end

function F.matchApplyWeaponSkin(char)
    if not _avatarItemsRegistered then
        _avatarItemsRegistered = F.registerWeaponAvatarItems(char)
    end

    local curWeapon = char.GetCurrentWeapon and char:GetCurrentWeapon()
    if not slua.isValid(curWeapon) then return false end

    local currentVisualID = 0
    pcall(function()
        local wac = curWeapon.WeaponAvatarComponent
        if slua.isValid(wac) then currentVisualID = wac.CachedLoadedID or 0 end
    end)

    local curWeaponResID = 0
    pcall(function() curWeaponResID = curWeapon:GetItemDefineID().TypeSpecificID end)
    local targetSkin = F.findTargetSkinForWeaponRes(curWeaponResID) or curWeaponResID

    local isVisualMatched = false
    if currentVisualID > 0 and currentVisualID == targetSkin then
        isVisualMatched = true
    end

    if not _G.SmartWeaponWatcherActive then
        _G.SmartWeaponWatcherActive = true
        pcall(function()
            local ticker = require("common.time_ticker")
            if ticker and ticker.AddTimerLoop then
                ticker.AddTimerLoop(0, function()
                    if not _G.LexusConfig.ModSkin then return end

                    if _G.AddOutfit and not _G.AddOutfit.isInRealMatch() then return end
                    
                    local pController = slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()
                    if not pController or not slua.isValid(pController) then return end
                    local pChar = pController:GetPlayerCharacterSafety()
                    if not pChar or not slua.isValid(pChar) then return end

                    local WeaponManager = pChar:GetWeaponManager()
                    if not WeaponManager or not slua.isValid(WeaponManager) then return end
                    local uWeaponList = WeaponManager:GetAllInventoryWeaponList(false)
                    if not uWeaponList or not slua.isValid(uWeaponList) then return end
                    
                    local count = uWeaponList:Num()
                    
                    for i = 0, count - 1 do
                        local wep = uWeaponList:Get(i)
                        if slua.isValid(wep) then
                            
                            local synSkinID = F.getSynMasterSkinID(wep)
                            local baseID = 0
                            pcall(function() baseID = wep:GetItemDefineID().TypeSpecificID end)
                            local tSkin = F.findTargetSkinForWeaponRes(baseID) or baseID

                            if synSkinID ~= tSkin or _G.LexusConfig.SkinAttachment then
                                if _G.AddOutfit and _G.AddOutfit.applySkinToWeapon then
                                    _G.AddOutfit.applySkinToWeapon(wep)
                                end
                            end
                        end
                    end
                end, -1, 0.4) 
            end
        end)
    end

    if isVisualMatched and not _G.LexusConfig.SkinAttachment then
        _weaponApplied = true
        return true
    end

    F.buildSkinMappings()
    local okSyn = F.applySkinToWeapon(curWeapon)

    return okSyn
end

local _matchTimer = nil
local _matchWearDone = false

function F.startMatchWatcher(char)
    if _matchTimer or PERF.matchActive then return end
    PERF.matchActive = true
    local skipWear = PERF.wearDoneThisMatch
    _matchWearDone = skipWear
    _avatarItemsRegistered = false
    _weaponDiagDone = false
    _weaponApplied = false
    _lastWeaponResID = 0
    local elapsed = 0

    _matchTimer = char:AddGameTimer(MATCH_TICK_SEC, true, function()
        
        if not _G.LexusConfig.ModSkin then return end
        
        elapsed = elapsed + MATCH_TICK_SEC
        local cur = F.getLocalChar()
        if not cur or not slua.isValid(cur) then return end

        if not _matchWearDone then
            _matchWearDone = F.matchApplyAllSlots(cur)
        end
        F.matchApplyHat(cur)
        F.matchApplyFaceWear(cur) 
        if not _weaponApplied then
            F.matchApplyWeaponSkin(cur)
        end
        if F.isCharacterAirborne(cur) then
            F.applyAirborneSlots(cur, true)
        end

        if (_matchWearDone and _weaponApplied) or elapsed >= MATCH_MAX_SEC then
            if _matchWearDone then
                PERF.wearDoneThisMatch = true
            end
            if _matchTimer and cur.RemoveGameTimer then
                pcall(function() cur:RemoveGameTimer(_matchTimer) end)
            end
            _matchTimer = nil
            PERF.matchActive = false
        end
    end)
end

function F.stopMatchWatcher()
    if _matchTimer then
        pcall(function()
            local char = F.getLocalChar()
            if char and char.RemoveGameTimer then char:RemoveGameTimer(_matchTimer) end
        end)
        _matchTimer = nil
    end
    PERF.matchActive = false
    PERF.wearDoneThisMatch = false
    _matchWearDone = false
    _avatarItemsRegistered = false
    _weaponApplied = false
    _weaponDiagDone = false
    _lastWeaponResID = 0
end

function F.hookAirborneCache()
    if _G.AddOutfitAirborneHooked then return end
    _G.AddOutfitAirborneHooked = true
    pcall(function()
        if not EventSystem or not EventSystem.registEvent then return end
        if EVENTTYPE_WARDROBE and EVENTID_WARDROBE_UPDATE_ITEM_LIST then
            EventSystem:registEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_ITEM_LIST, function()
                F.syncAirborneCacheFromLobby()
            end)
        end
    end)
end

function F.hookPutOnRsp()
    pcall(function()
        local wl = require("client.slua.logic.wardrobe.logic_wardrobe_new")
        local o = wl.on_puton_rsp
        wl.on_puton_rsp = function(self, res, item, olditem, index, extra)
            o(self, res, item, olditem, index, extra)
            if not item or not item.instid then return end
            local resID = tonumber(item.res_id)
            local insID = tonumber(item.instid)
            if not resID or not insID then return end
            local c = F.cfg(resID)
            local st = F.subType(c)
            if st == OUTFIT_SUB then
                F.saveEquip(resID, insID)
            elseif st == HAT_SUB or FACE_SUBS[st] or BODY_SUBS[st] or HELMET_SUBS[st]
                or st == PARACHUTE_SUB or F.isGlideRes(resID) or st == GLOVES_SUB then
                F.saveEquip(resID, insID)
            elseif F.isParachuteRes(resID) or F.isGlideRes(resID) then
                F.saveEquip(resID, insID)
            elseif HEAD_SUBS[st] then
                F.saveEquip(resID, insID)
            elseif GUN_SUB[st] then
                local wid = F.weaponIdFromSkin(resID)
                if wid then F.cacheWeaponSkinFromIns(wid, insID) end
            elseif st == MELEE_ID then
                F.cacheWeaponSkinFromIns(MELEE_ID, insID)
            elseif F.isInjectedIns(insID) then
                F.saveEquip(resID, insID)
            end
        end
    end)
end

function F.hookLobbyWeaponCache()
    if _G.AddOutfitLobbyWeaponCacheHooked then return end
    _G.AddOutfitLobbyWeaponCacheHooked = true
    pcall(function()
        local Arm = require("client.logic.armory.logic_armory")
        local oRsp = Arm.install_weapon_skin_rsp
        Arm.install_weapon_skin_rsp = function(client_data, errorCode, weapon_id, instanceID)
            oRsp(client_data, errorCode, weapon_id, instanceID)
            if (errorCode == 0 or errorCode == NET_OK) and F.isWeaponSkinIns(instanceID) then
                F.cacheWeaponSkinFromIns(weapon_id, instanceID)
            end
        end
        local oH = Arm.HandleWeaponSkinChange
        Arm.HandleWeaponSkinChange = function(client_data, weapon_id, instanceID)
            oH(client_data, weapon_id, instanceID)
            if F.isWeaponSkinIns(instanceID) then
                F.cacheWeaponSkinFromIns(weapon_id, instanceID)
            end
        end
    end)
    pcall(function()
        local wgl = require("client.slua.logic.wardrobe.logic_wardrobe_gun")
        local o = wgl.on_put_on_weapon_wear_rsp
        wgl.on_put_on_weapon_wear_rsp = function(self, client_data, res, weapon_id, new_skin_id, extra_weapon_list)
            o(self, client_data, res, weapon_id, new_skin_id, extra_weapon_list)
            if res == 0 or res == NET_OK then
                F.cacheWeaponSkinFromIns(weapon_id, new_skin_id)
            end
        end
    end)
    pcall(function()
        if not EventSystem or not EventSystem.registEvent then return end
        if EVENTTYPE_WARDROBE and EVENTID_WARDROBE_UPDATE_CURRENT_PUT_ON_GUN then
            EventSystem:registEvent(EVENTTYPE_WARDROBE, EVENTID_WARDROBE_UPDATE_CURRENT_PUT_ON_GUN, function(_, _, resOrFlag, weapon_id)
                weapon_id = tonumber(weapon_id)
                if weapon_id and weapon_id > 0 then
                    pcall(function()
                        local wgl = require("client.slua.logic.wardrobe.logic_wardrobe_gun")
                        local insID = tonumber(wgl:GetSkinIdByWeaponID(weapon_id)) or 0
                        if insID > 0 then F.cacheWeaponSkinFromIns(weapon_id, insID) end
                    end)
                elseif tonumber(resOrFlag) and tonumber(resOrFlag) > 100000 then
                    pcall(function()
                        local wid = F.weaponIdFromSkin(resOrFlag)
                        if wid then
                            local wd = require("client.slua.logic.wardrobe.wardrobe_data")
                            local ins = wd.GetWardrobeInsIdByResId and wd:GetWardrobeInsIdByResId(resOrFlag)
                            if ins and ins > 0 then F.cacheWeaponSkinFromIns(wid, ins) end
                        end
                    end)
                end
            end)
        end
    end)
    pcall(function()
        local WRH = require("client.network.Protocol.WardRobeHandler")
        local oHeadReq = WRH.send_depot_set_head_show_req
        WRH.send_depot_set_head_show_req = function(insID)
            insID = tonumber(insID) or 0
            if insID > 0 and F.isInjectedIns(insID) then
                local wd = require("client.slua.logic.wardrobe.wardrobe_data")
                local d = wd:GetHallDepotItemDataByInsID(insID)
                if d and d.resID then
                    F.saveEquip(tonumber(d.resID), insID)
                end
                local fbd = require("client.slua.logic.wardrobe.fashionbag.fashionbag_data")
                fbd:SetHeadShow(insID)
                WRH.on_depot_set_head_show_rsp(NET_OK, insID)
                return
            end
            return oHeadReq(insID)
        end
        local oHead = WRH.on_depot_set_head_show_rsp
        WRH.on_depot_set_head_show_rsp = function(err_code, id)
            oHead(err_code, id)
            if err_code ~= 0 and err_code ~= NET_OK then return end
            id = tonumber(id) or 0
            if id <= 0 then return end
            local wd = require("client.slua.logic.wardrobe.wardrobe_data")
            local d = wd:GetHallDepotItemDataByInsID(id)
            if d and d.resID then
                local st = tonumber(d.itemSubType or F.subType(F.cfg(d.resID)))
                if st == HAT_SUB or HELMET_SUBS[st] then
                    F.saveEquip(tonumber(d.resID), id)
                end
            end
        end
    end)
end

function F.hookWardrobePutOnReq()
    pcall(function()
        local wl = require("client.slua.logic.wardrobe.logic_wardrobe_new")
        if wl._AddOutfitPutOnReqHooked then return end
        wl._AddOutfitPutOnReqHooked = true
        local oReq = wl.wardrobe_puton_req
        wl.wardrobe_puton_req = function(self, insID, extra)
            insID = tonumber(insID)
            F.ensureDepotItemValid(insID)
            if F.tryLocalWearByIns(insID) then return end
            return oReq(self, insID, extra)
        end
        if not wl._AddOutfitPutOnDataHooked then
            wl._AddOutfitPutOnDataHooked = true
            local oData = wl.wardrobe_puton_data_req
            wl.wardrobe_puton_data_req = function(self, itemData)
                if itemData then
                    local insID = tonumber(itemData.ins_id or itemData.insID)
                    local resID = tonumber(itemData.res_id or itemData.resID)
                    F.clearItemExpire(itemData, insID, resID)
                    F.ensureDepotItemValid(insID, resID)
                end
                return oData(self, itemData)
            end
        end
    end)
end

local _bootstrapNotified = false

function F.bootstrapMatch(char)
    char = char or F.getLocalChar()
    if not char or not slua.isValid(char) then return false end
    if PERF.matchActive then return true end
    local now = os.clock()
    if (now - PERF.lastBootstrapAt) < BOOTSTRAP_COOLDOWN then return false end
    PERF.lastBootstrapAt = now
    F.syncWeaponCacheFromLobby(true)
    F.applyPersistSlotsToCache()
    F.cleanArmoryPollution()
    F.syncGlobalWearSkins()
    F.syncAirborneToDataMgr()
    pcall(function() F.applyAirborneSlots(char, F.isCharacterAirborne(char)) end)
    F.syncVehicleCacheFromDataMgr()
    F.syncVehicleSlotsToDataMgr()
    pcall(function() F.applyVehicleSkinsToPC(F.getPC()) end)
    F.startVehicleSkinTicker()
    pcall(function()
        local v = F.getMatchVehicle()
        if slua.isValid(v) then F.autoApplyVehicleSkinOnEnter(v) end
    end)
    _weaponApplied = false
    _weaponDiagDone = false
    _matchApplied = false
    if not _bootstrapNotified then
        _bootstrapNotified = true
    end
    F.startMatchWatcher(char)
    return true
end

function F.hookMatchAvatar()
    pcall(function()
        local CAC = require("GameLua.Mod.Library.GamePlay.Avatar.Component.CharacterAvatarComponent")
        local o = CAC.OnAvatarAllMeshLoadedLua
        CAC.OnAvatarAllMeshLoadedLua = function(self)
            o(self)
            pcall(function()
                if self.IsLobbyActor and self:IsLobbyActor() then return end
                local isSelf = self.IsSelf and self:IsSelf()
                if not isSelf then return end
                if PERF.wearDoneThisMatch or PERF.matchActive then return end
                local char = F.getLocalChar()
                if char and char.AddGameTimer then
                    char:AddGameTimer(0.5, false, function() F.bootstrapMatch(char) end)
                end
            end)
        end
    end)
    pcall(function()
        local WAC = require("GameLua.Mod.Library.GamePlay.Avatar.Component.WeaponAvatarComponent")
        local oLoad = WAC.OnWeaponAvatarLoadedLua
        WAC.OnWeaponAvatarLoadedLua = function(self, slotID, definedID)
            oLoad(self, slotID, definedID)
            pcall(function()
                if self.IsLobbyActor and self:IsLobbyActor() then return end
                local isSelf = self.IsSelf and self:IsSelf()
                if not isSelf then return end
                local char = F.getLocalChar()
                if not char then return end
                _weaponApplied = false
                if not PERF.matchActive then F.bootstrapMatch(char)
                elseif char.AddGameTimer then
                    char:AddGameTimer(0.25, false, function()
                        local c = F.getLocalChar()
                        if c then F.matchApplyWeaponSkin(c) end
                    end)
                end
            end)
        end
    end)
end

function F.hookVehicleInfoInit()
    pcall(function()
        if DataMgr._AddOutfitVehInfoHooked then return end
        DataMgr._AddOutfitVehInfoHooked = true
        local orig = DataMgr.InitVehicleInfo
        DataMgr.InitVehicleInfo = function(vehicle_info, vst_skin)
            vehicle_info = F.mergeInjectedIntoVehicleSlotList(vehicle_info)
            orig(vehicle_info, vst_skin)
            F.later(0.15, function()
                F.reapplyVehicleSlotsFromConfig()
                F.reapplyHallThemeFromConfig()
                LOBBY.reapplyDone = false
                LOBBY.reapplyScheduled = false
                F.scheduleLobbyReapplyOnce()
            end)
        end
    end)
end

function F.hookVehicleSkinDataInit()
    pcall(function()
        if DataMgr._AddOutfitVehSkinDataHooked then return end
        DataMgr._AddOutfitVehSkinDataHooked = true
        local origInit = DataMgr.InitVehicleSkinData
        DataMgr.InitVehicleSkinData = function(data)
            data = F.mergeInjectedVehicleSkinTable(data)
            origInit(data)
            F.later(0.1, function()
                F.equipVehicleTypesFromConfig(PERSIST.configVehicleSlots)
            end)
        end
        local origUpd = DataMgr.UpdateVehicleSkin
        DataMgr.UpdateVehicleSkin = function(itemSubType, putOnId)
            origUpd(itemSubType, putOnId)
            if not _G.AddOutfitApplyingConfig and F.isInjectedIns(putOnId) then
                F.setLobbyVehicleManual(itemSubType, R.insToRes[putOnId], putOnId)
            end
        end
    end)
    pcall(function()
        local HallThemeUtils = require("client.logic.lobby.hall_theme_utils")
        if HallThemeUtils._AddOutfitLobbyVehHooked then return end
        HallThemeUtils._AddOutfitLobbyVehHooked = true
        local orig = HallThemeUtils.ProcPutOnVehicle
        HallThemeUtils.ProcPutOnVehicle = function(putOnItem, bShowVehicle)
            orig(putOnItem, bShowVehicle)
            if not _G.AddOutfitApplyingConfig and putOnItem then
                local ins = tonumber(putOnItem.instid)
                local res = tonumber(putOnItem.res_id)
                if ins and F.isInjectedIns(ins) then
                    F.setLobbyVehicleManual(F.vehicleSubType(res or R.insToRes[ins]), res or R.insToRes[ins], ins)
                end
            end
        end
    end)
end

function F.hookHallTheme()
    pcall(function()
        local HT = require("client.logic.lobby.hall_theme_utils")
        if HT._AddOutfitHallThemeHooked then return end
        HT._AddOutfitHallThemeHooked = true
        local orig = HT.ProcPutOnHallTheme
        HT.ProcPutOnHallTheme = function(putOnItem, putOffItem)
            orig(putOnItem, putOffItem)
            if not _G.AddOutfitApplyingTheme and putOnItem then
                local ins = tonumber(putOnItem.instid)
                local res = tonumber(putOnItem.res_id)
                if ins and F.isInjectedIns(ins) then
                    F.setHallThemeManual(res or R.insToRes[ins], ins)
                end
            end
        end
    end)
end

function F.hookGarageTheme()
    pcall(function()
        local TeamupHandler = require("client.network.Protocol.TeamupHandler")
        local ModuleManager = require("client.module_framework.ModuleManager")
        if not TeamupHandler then return end

        local o_send_update = TeamupHandler.send_update_car_main_page_slot_req
        if o_send_update and not TeamupHandler._AddOutfitGarageUpdateHooked then
            TeamupHandler._AddOutfitGarageUpdateHooked = true
            TeamupHandler.send_update_car_main_page_slot_req = function(slot_id, item_inst_id)

                if F.isInRealMatch() then 
                    return o_send_update(slot_id, item_inst_id) 
                end

                if F.isInjectedIns(tonumber(item_inst_id)) then
                    local resID = R.insToRes[tonumber(item_inst_id)]
                    local GarageThemeSystem = ModuleManager.GetModule(ModuleManager.LobbyModuleConfig.GarageThemeSystem)
                    if not GarageThemeSystem then return end

                    GarageThemeSystem.GarageVehicleInfo[slot_id] = {
                        inst_id = tonumber(item_inst_id),
                        res_id = resID
                    }

                    for k, v in pairs(GarageThemeSystem.GarageVehicleInfo) do
                        if k ~= slot_id and v.inst_id == tonumber(item_inst_id) then
                            GarageThemeSystem.GarageVehicleInfo[k] = nil
                        end
                    end

                    pcall(function() GarageThemeSystem:ReportSpecialEffectTlog() end)
                    if EventSystem and EVENTTYPE_LOBBY_THEME and EVENTID_GARAGE_VEHICLE_DATA_CHANGE then
                        EventSystem:postEvent(EVENTTYPE_LOBBY_THEME, EVENTID_GARAGE_VEHICLE_DATA_CHANGE)
                    end

                    local itemCfg = F.cfg(resID)
                    if itemCfg and DataMgr and DataMgr.UpdateVehicleSkin then
                        local subType = itemCfg.ItemSubType or itemCfg.itemSubType
                        DataMgr.UpdateVehicleSkin(subType, tonumber(item_inst_id))
                    end
                    if DataMgr then DataMgr.vst_skin = tonumber(item_inst_id) end
                    
                    pcall(function()
                        local HallThemeUtils = require("client.logic.lobby.hall_theme_utils")
                        if HallThemeUtils then
                            if HallThemeUtils.UpdateThemeVehicleShow then HallThemeUtils.UpdateThemeVehicleShow() end
                            if HallThemeUtils.ShowThemeVehicle then HallThemeUtils.ShowThemeVehicle() end
                        end
                    end)
                    return
                end
                return o_send_update(slot_id, item_inst_id)
            end
        end

        local o_send_batch = TeamupHandler.send_batch_put_on_sportscar_req
        if o_send_batch and not TeamupHandler._AddOutfitGarageBatchHooked then
            TeamupHandler._AddOutfitGarageBatchHooked = true
            TeamupHandler.send_batch_put_on_sportscar_req = function(instid_list)

                if F.isInRealMatch() then 
                    return o_send_batch(instid_list) 
                end

                if type(instid_list) ~= "table" then
                    return o_send_batch(instid_list)
                end

                local hasInjected = false
                for slot_id, item_inst_id in pairs(instid_list) do
                    if F.isInjectedIns(tonumber(item_inst_id)) then
                        hasInjected = true
                        break
                    end
                end

                if not hasInjected then
                    return o_send_batch(instid_list)
                end

                local GarageThemeSystem = ModuleManager.GetModule(ModuleManager.LobbyModuleConfig.GarageThemeSystem)
                if not GarageThemeSystem then return end

                for slot_id, item_inst_id in pairs(instid_list) do
                    local insID = tonumber(item_inst_id)
                    if F.isInjectedIns(insID) then
                        local resID = R.insToRes[insID]
                        if insID ~= 0 and resID then
                            GarageThemeSystem.GarageVehicleInfo[slot_id] = {
                                inst_id = insID,
                                res_id = resID
                            }
                        else
                            GarageThemeSystem.GarageVehicleInfo[slot_id] = nil
                        end
                    end
                end

                pcall(function() GarageThemeSystem:ReportSpecialEffectTlog() end)
                if EventSystem and EVENTTYPE_LOBBY_THEME and EVENTID_GARAGE_VEHICLE_DATA_CHANGE then
                    EventSystem:postEvent(EVENTTYPE_LOBBY_THEME, EVENTID_GARAGE_VEHICLE_DATA_CHANGE)
                end

                local nonInjected = {}
                for slot_id, item_inst_id in pairs(instid_list) do
                    if not F.isInjectedIns(tonumber(item_inst_id)) then
                        nonInjected[slot_id] = item_inst_id
                    end
                end
                if next(nonInjected) then
                    return o_send_batch(nonInjected)
                end
            end
        end
    end)
end

function F.hookEnterGame()
    if _G.AddOutfitEnterGameHooked then return end
    _G.AddOutfitEnterGameHooked = true
    pcall(function()
        if EventSystem and EventSystem.registEvent and EVENTTYPE_LOBBY and EVENTID_ENTER_GAME_BEGIN then
            EventSystem:registEvent(EVENTTYPE_LOBBY, EVENTID_ENTER_GAME_BEGIN, function()
                F.perfInvalidateLobby()
                F.syncWeaponCacheFromLobby(true)
                F.reapplyVehicleSlotsFromConfig(true)
                F.reapplyHallThemeFromConfig(true)
                pcall(F.applyVehicleSkinsToPC)
                F.stopMatchWatcher()
                _bootstrapNotified = false
            end)
        end
    end)
end

function F.afterInjectApply(firstTime)
    F.mergeInjectedArmorySkins()
    F.cleanArmoryPollution()
    if firstTime then
        F.refreshWardrobeOnce()
        F.persistApplyLoaded()
        F.hookGarageTheme()
        F.syncLobbyVehicleResFromIns()
        F.reapplyVehicleSlotsFromConfig(true)
        F.reapplyHallThemeFromConfig(true)
        F.reapplyWeaponsFromConfig()
        F.scheduleLobbyReapplyOnce()
    else
        F.reapplyWeaponsFromConfig()
    end
end

local EquippedSkinScan = { skins = {}, lastScan = 0 }

function F.getAppliedWeaponSkinByBase(baseWeaponID)
    baseWeaponID = tonumber(baseWeaponID) or 0
    if baseWeaponID <= 0 then return nil end
    local now = os.clock()
    if not EquippedSkinScan.skins or (now - (EquippedSkinScan.lastScan or 0)) > 2.0 then
        EquippedSkinScan.lastScan = now
        local fresh = {}
        pcall(function()
            local char = F.getLocalChar()
            if not char or not slua.isValid(char) then return end
            local WeaponManager = nil
            pcall(function() if char.GetWeaponManager then WeaponManager = char:GetWeaponManager() end end)
            if not slua.isValid(WeaponManager) then return end
            local uWeaponList = nil
            pcall(function() if WeaponManager.GetAllInventoryWeaponList then uWeaponList = WeaponManager:GetAllInventoryWeaponList(false) end end)
            if not slua.isValid(uWeaponList) then return end
            local count = 0
            pcall(function() if type(uWeaponList.Num) == "function" then count = uWeaponList:Num() end end)
            for i = 0, count - 1 do
                local wep = nil
                pcall(function() if type(uWeaponList.Get) == "function" then wep = uWeaponList:Get(i) end end)
                if slua.isValid(wep) then
                    local baseID = 0
                    pcall(function()
                        if wep.GetWeaponID then baseID = tonumber(wep:GetWeaponID()) or 0 end
                        if baseID <= 0 then
                            local did = nil
                            if wep.GetItemDefineID then did = wep:GetItemDefineID() end
                            if did and slua.isValid(did) then baseID = tonumber(did.TypeSpecificID) or 0 end
                        end
                    end)
                    local skinID = tonumber(F.getSynMasterSkinID(wep)) or 0
                    if baseID > 0 and skinID > 1000000 then
                        fresh[baseID] = skinID
                    end
                end
            end
        end)
        EquippedSkinScan.skins = fresh
    end
    return EquippedSkinScan.skins[baseWeaponID]
end

function F.baseWeaponIDFromAny(skinOrBaseID)
    skinOrBaseID = tonumber(skinOrBaseID) or 0
    if skinOrBaseID <= 0 then return 0 end
    if skinOrBaseID < 1000000 then return skinOrBaseID end
    local s = tostring(skinOrBaseID)
    if #s >= 9 then
        local base = tonumber(string.sub(s, 2, 7))
        if base and base > 100000 then return base end
    end
    local m = CDataTable and CDataTable.GetTableData and CDataTable.GetTableData("WeaponSkinMapping", skinOrBaseID)
    if m and m.WeaponID then
        local wid = tonumber(m.WeaponID)
        if wid and wid > 0 then return wid end
    end
    return skinOrBaseID
end

function F.getModSkinForWeapon(wid)
    local lookupID = F.baseWeaponIDFromAny(wid)
    local skinID = 0
    pcall(function()
        if _G.AddOutfitLastAppliedSkin and _G.AddOutfitLastAppliedSkin[lookupID] then
            skinID = tonumber(_G.AddOutfitLastAppliedSkin[lookupID]) or 0
        end
    end)
    if not skinID or skinID <= 0 then
        pcall(function() skinID = tonumber(F.getAppliedWeaponSkinByBase(lookupID)) or 0 end)
    end
    if not skinID or skinID <= 0 then
        pcall(function() skinID = tonumber(F.findTargetSkinForWeaponRes(lookupID)) or 0 end)
    end
    return tonumber(skinID) or 0
end

local DynamicAttachMapCache = {}

function F.getDynamicAttachmentSkinMap(skinID)
    skinID = tonumber(skinID) or 0
    if skinID <= 0 then return nil end
    if DynamicAttachMapCache[skinID] ~= nil then
        return DynamicAttachMapCache[skinID] 
    end
    local result = nil
    pcall(function()
        local rawList = nil
        local itemCfg = CDataTable.GetTableData("Item", skinID)
        if itemCfg and itemCfg.BPID then
            local bpCfg = CDataTable.GetTableData("WeaponAttrBPTable", itemCfg.BPID)
            if bpCfg then rawList = bpCfg.AttachmentSkinIDList end
        end
        if (not rawList or rawList == "") then
            local mapCfg = CDataTable.GetTableData("WeaponSkinMapping", skinID)
            if mapCfg then rawList = mapCfg.AttachmentSkinIDList end
        end
        if rawList and rawList ~= "" then
            local StringUtil = require("common.string_util")
            result = {}
            for _, v in pairs(StringUtil.Split(rawList, "|")) do
                local parts = StringUtil.Split(v, "-")
                local baseId = tonumber(parts[1]) or 0
                local attachSkinId = tonumber(parts[2]) or 0
                if baseId > 0 and attachSkinId > 0 then
                    result[baseId] = attachSkinId
                end
            end
            if not next(result) then result = nil end
        end
    end)
    DynamicAttachMapCache[skinID] = result
    return result
end

local AttachSkinScan = { last = 0, map = nil }

function F.getAttachmentSkinForBase(baseAttachID, specificWeaponSkinID)
    baseAttachID = tonumber(baseAttachID) or 0
    if baseAttachID <= 0 then return nil end
    if not (_G.LexusConfig and _G.LexusConfig.ModSkin == true) then return nil end
    
    if specificWeaponSkinID and specificWeaponSkinID > 1000000 then
        local dyn = nil
        pcall(function() dyn = F.getDynamicAttachmentSkinMap(specificWeaponSkinID) end)
        if dyn and dyn[baseAttachID] then
            local s = tonumber(dyn[baseAttachID])
            if s and s > 0 then return s end
        end
        local cfg = _G.VIP_Attachments and _G.VIP_Attachments[specificWeaponSkinID]
        if cfg then
            for base, idx in pairs(_G.BaseAttachToIndex or {}) do
                if tonumber(base) == baseAttachID then
                    local s = tonumber(cfg[idx])
                    if s and s > 0 then return s end
                end
            end
        end
    end

    local now = os.clock()
    if not AttachSkinScan.map or (now - (AttachSkinScan.last or 0)) > 2.0 then
        AttachSkinScan.last = now
        local fresh = {}
        pcall(function()
            local char = F.getLocalChar()
            if not char or not slua.isValid(char) then return end
            local WeaponManager = nil
            pcall(function() if char.GetWeaponManager then WeaponManager = char:GetWeaponManager() end end)
            if not slua.isValid(WeaponManager) then return end
            local uWeaponList = nil
            pcall(function() if WeaponManager.GetAllInventoryWeaponList then uWeaponList = WeaponManager:GetAllInventoryWeaponList(false) end end)
            if not slua.isValid(uWeaponList) then return end
            local count = 0
            pcall(function() if type(uWeaponList.Num) == "function" then count = uWeaponList:Num() end end)
            for i = 0, count - 1 do
                local wep = nil
                pcall(function() if type(uWeaponList.Get) == "function" then wep = uWeaponList:Get(i) end end)
                if slua.isValid(wep) then
                    local rawID = tonumber(F.getSynMasterSkinID(wep)) or 0
                    local skinID = 0
                    if rawID > 0 then
                        skinID = F.getModSkinForWeapon(rawID)
                        if not skinID or skinID <= 0 then skinID = rawID end
                    end
                    
                    if skinID > 1000000 then
                        local dyn = nil
                        pcall(function() dyn = F.getDynamicAttachmentSkinMap(skinID) end)
                        if dyn then
                            for base, skin in pairs(dyn) do
                                base = tonumber(base)
                                skin = tonumber(skin)
                                if base and skin and base > 0 and skin > 0 then fresh[base] = skin end
                            end
                        end
                        local cfg = _G.VIP_Attachments and _G.VIP_Attachments[skinID]
                        if cfg then
                            for base, idx in pairs(_G.BaseAttachToIndex or {}) do
                                local v = tonumber(cfg[idx]) or 0
                                if v > 0 then fresh[base] = v end
                            end
                        end
                    end
                end
            end
        end)
        AttachSkinScan.map = fresh
    end
    return AttachSkinScan.map[baseAttachID]
end

    function F.hookMotionEquip()
        pcall(function()
            local wl = require("client.slua.logic.wardrobe.logic_wardrobe_new")
            if wl._lava_hooked_motion then return end
            wl._lava_hooked_motion = true

            local origEquip = wl.EquipMotion
            wl.EquipMotion = function(self, instid, dst_slot)
                instid = tonumber(instid)
                if instid and F.isInjectedIns(instid) then
                    local insSlot = 0
                    for i, v in ipairs(DataMgr.MotionSlotList) do
                        if v == instid then insSlot = i; break end
                    end
                    if insSlot > 0 then
                        local curIns = DataMgr.MotionSlotList[dst_slot]
                        if curIns == instid then return end
                        DataMgr.MotionSlotList[insSlot] = curIns or 0
                        DataMgr.MotionSlotList[dst_slot] = instid
                    else
                        while #DataMgr.MotionSlotList < dst_slot do
                            table.insert(DataMgr.MotionSlotList, 0)
                        end
                        DataMgr.MotionSlotList[dst_slot] = instid
                    end
                    if EventSystem and EVENTTYPE_MOTION and EVENTID_MOTION_UPDATE_SLOT_LIST then
                        EventSystem:postEvent(EVENTTYPE_MOTION, EVENTID_MOTION_UPDATE_SLOT_LIST)
                    end
                    pcall(F.persistMarkDirty)
                    return
                end
                return origEquip(self, instid, dst_slot)
            end

            local origUnequip = wl.unequip_motion_req
            wl.unequip_motion_req = function(self, instid, slot)
                instid = tonumber(instid)
                if instid and F.isInjectedIns(instid) then
                    for i, v in ipairs(DataMgr.MotionSlotList) do
                        if v == instid then
                            table.remove(DataMgr.MotionSlotList, i)
                            break
                        end
                    end
                    if EventSystem and EVENTTYPE_MOTION and EVENTID_MOTION_UPDATE_SLOT_LIST then
                        EventSystem:postEvent(EVENTTYPE_MOTION, EVENTID_MOTION_UPDATE_SLOT_LIST)
                    end
                    pcall(F.persistMarkDirty)
                    return
                end
                return origUnequip(self, instid, slot)
            end
        end)
    end

    local _emoteSlotKey = nil
    local _emoteSlotCache = {}
    function F.getInjectedEmotes()
        local slotList = DataMgr and DataMgr.MotionSlotList or {}
        local key = table.concat(slotList, ",")
        if key == _emoteSlotKey then return _emoteSlotCache end
        _emoteSlotKey = key
        _emoteSlotCache = {}
        for _, insID in ipairs(slotList) do
            insID = tonumber(insID)
            if insID and insID > 0 and F.isInjectedIns(insID) then
                local resID = R.insToRes[insID]
                if resID then
                    local c = F.cfg(resID)
                    if c and tonumber(c.ItemType or c.itemType) == 22 then
                        _emoteSlotCache[#_emoteSlotCache + 1] = {
                            resID = resID,
                            name = c.ItemName or "",
                            icon = c.ItemSmallIcon or c.ItemIcon or ""
                        }
                    end
                end
            end
        end
        return _emoteSlotCache
    end

    function F.hookIngameEmote()
        pcall(function()
            local QEU = require("GameLua.Mod.BaseMod.Client.Emote.QuickExpressionUtils")
            if QEU._lava_hooked_emote then return end
            QEU._lava_hooked_emote = true

            local origGetList = QEU.GetShowExpressionList
            QEU.GetShowExpressionList = function()
                local tShowEmoteList, nWeaponEmoteId = origGetList()
                tShowEmoteList = tShowEmoteList or {}
                
                if _G.LexusConfig and _G.LexusConfig.ModEmote then
                    local emotes = F.getInjectedEmotes()
                    if #emotes > 0 then
                        local existingIDs = {}
                        for _, existing in pairs(tShowEmoteList) do
                            if existing.DefineID then
                                existingIDs[tonumber(existing.DefineID.TypeSpecificID) or 0] = true
                            end
                        end
                        for _, em in ipairs(emotes) do
                            if not existingIDs[em.resID] then
                                tShowEmoteList[#tShowEmoteList + 1] = {
                                    DefineID = {TypeSpecificID = em.resID},
                                    Name = em.name
                                }
                            end
                        end
                    end
                end
                return tShowEmoteList, nWeaponEmoteId
            end
        end)

        pcall(function()
            local QE = require("GameLua.Mod.BaseMod.Client.Emote.QuickExpression")
            if QE._lava_hooked_emote_img then return end
            QE._lava_hooked_emote_img = true

            local origGetImg = QE.GetEmoteImagePalthMap
            QE.GetEmoteImagePalthMap = function(self, ...)
                origGetImg(self, ...)
                if _G.LexusConfig and _G.LexusConfig.ModEmote then
                    local emotes = F.getInjectedEmotes()
                    for _, em in ipairs(emotes) do
                        if em.icon ~= "" then
                            self.ItemIDToImagePathMap[em.resID] = em.icon
                        end
                    end
                end
            end
        end)

        pcall(function()
            local le = require("GameLua.Mod.Library.GamePlay.Avatar.Emote.logic_emote")
            if le._lava_hooked_emote_exist then return end
            le._lava_hooked_emote_exist = true

            local origExist = le.IsEmoteExist
            le.IsEmoteExist = function(EmoteID)
                if _G.LexusConfig and _G.LexusConfig.ModEmote and F.isInjectedRes(tonumber(EmoteID)) then return true end
                return origExist(EmoteID)
            end

            local origDownloaded = le.CheckEmoteDownloaded
            if origDownloaded then
                le.CheckEmoteDownloaded = function(EmoteID, bUseCache, bLobby, bForeceLobby)
                    if _G.LexusConfig and _G.LexusConfig.ModEmote and F.isInjectedRes(tonumber(EmoteID)) then return true end
                    return origDownloaded(EmoteID, bUseCache, bLobby, bForeceLobby)
                end
            end
        end)
    end

function F.start()
    F.restorePufferHooks()
    F.buildSkinMappings()
    if not _G.AddOutfitPersistLoaded then
        _G.AddOutfitPersistLoaded = true
        F.persistLoadFromDisk()
    end
    F.applyPersistSlotsToCache()
    F.syncGlobalWearSkins()
    
    _G.apply_vehicle_skin = F.matchApplyVehicleSkin
    _G.skinIdMappings = _G.AddOutfitSkinIdMappings
    
    F.hookDepotInit()
    F.hookWardrobeData()
    F.hookPageFilter()
    F.hookArmory()
    F.hookGunSkinId()
    F.hookPutOn()
    F.hookPutDown()
    F.hookVehicles()
    F.hookAirborneClick()
    F.hookVehicleInfoInit()
    F.hookVehicleSkinDataInit()
    F.hookHallTheme()
    F.hookWeaponWear()
    F.hookNotice()
    F.hookAvatarValid()
    F.hookPutOnRsp()
    F.hookAirborneCache()
    F.hookLobbyWeaponCache()
    F.hookLobbySwipePersistence()
    F.hookWardrobePutOnReq()
    F.hookWardrobeWearClicks()
    F.hookMatchAvatar()
    F.hookBackpackValid()
    F.hookEquipMapping()
    F.hookWeaponSpawn()
    F.hookMotionEquip()
    F.hookIngameEmote()

    pcall(function()
        local BPL = require("GameLua.Mod.BaseMod.Client.Backpack.BackPackFunctionLibrary")
        if BPL and type(BPL.GetWeaponAvatarRes) == "function" and not BPL._lex_hooked_avatar_v2 then
            BPL._lex_hooked_avatar_v2 = true
            local _origGetRes = BPL.GetWeaponAvatarRes
            BPL.GetWeaponAvatarRes = function(WeaponID, AdditionalDataArray)
                local origID, origDIY = nil, nil
                pcall(function() origID, origDIY = _origGetRes(WeaponID, AdditionalDataArray) end)
                local wid = tonumber(WeaponID) or 0
                if wid > 0 and _G.LexusConfig and _G.LexusConfig.ModSkin == true then
                    local skinID = F.getModSkinForWeapon(wid)
                    if skinID > 1000000 and skinID ~= wid and F.cfg(skinID) then
                        return skinID, origDIY
                    end
                end
                return origID, origDIY
            end
        end
    end)

    pcall(function()
        local function lexDbg(msg)
            pcall(function()
                if Client and type(Client.SaveStringToFile) == "function" then
                    Client.SaveStringToFile(tostring(msg or ""), "SaveGames/lex_attach_debug.txt")
                end
            end)
        end

        local MyMainWeaponInfoItemUI = require("GameLua.Mod.BaseMod.Client.Backpack.MainWeaponInfoItemUI")
        local MyFittingSlotItemUI = nil
        pcall(function() MyFittingSlotItemUI = require("GameLua.Mod.BaseMod.Client.Backpack.FittingSlotItemUI") end)

        if MyMainWeaponInfoItemUI and MyMainWeaponInfoItemUI.__inner_impl and MyMainWeaponInfoItemUI.__inner_impl.UpdateWeaponAppearanceInfo then
            if not MyMainWeaponInfoItemUI.__inner_impl._lex_appearance_v3 then
                MyMainWeaponInfoItemUI.__inner_impl._lex_appearance_v3 = true
                local orig = MyMainWeaponInfoItemUI.__inner_impl.UpdateWeaponAppearanceInfo
                MyMainWeaponInfoItemUI.__inner_impl.UpdateWeaponAppearanceInfo = function(self, TypeSpecificID, BattleData, DragOrigin)
                    pcall(function()
                        local baseID = F.baseWeaponIDFromAny(TypeSpecificID)
                        local skinID = F.getModSkinForWeapon(TypeSpecificID)
                        self.NVHWeaponBaseID = baseID
                        self.NVHWeaponSkinID = skinID
                        _G.LexusCurrentBackpackWeaponSkin = skinID
                    end)
                    return orig(self, TypeSpecificID, BattleData, DragOrigin)
                end
                lexDbg("hook appearance OK")
            end
        end

        if MyFittingSlotItemUI and MyFittingSlotItemUI.__inner_impl and MyFittingSlotItemUI.__inner_impl.UpdateSlotItem then
            if not MyFittingSlotItemUI.__inner_impl._lex_slot_v3 then
                MyFittingSlotItemUI.__inner_impl._lex_slot_v3 = true
                local orig = MyFittingSlotItemUI.__inner_impl.UpdateSlotItem
                MyFittingSlotItemUI.__inner_impl.UpdateSlotItem = function(self, resID, defineID, dragOrigin, additionalDataType)
                    local renderID = resID
                    local patchedDefineID = defineID
                    if _G.LexusConfig.SkinAttachment then 
                        pcall(function()
                            local baseID = tonumber(resID) or 0
                            if baseID > 0 and baseID < 1000000 then
                                local weaponSkinID = _G.LexusCurrentBackpackWeaponSkin
                                pcall(function()
                                    if self and self.parentWeaponInfo and self.parentWeaponInfo.NVHWeaponSkinID then
                                        weaponSkinID = tonumber(self.parentWeaponInfo.NVHWeaponSkinID) or weaponSkinID
                                    end
                                end)
                                
                                local skinID = F.getAttachmentSkinForBase(baseID, weaponSkinID)
                                if skinID then
                                    renderID = skinID
                                    lexDbg("slot res=" .. tostring(resID) .. " -> skin=" .. tostring(skinID))

                                    pcall(function()
                                        if defineID and defineID.clone then
                                            patchedDefineID = defineID:clone()
                                        end
                                        if not patchedDefineID then patchedDefineID = defineID end
                                        patchedDefineID.TypeSpecificID = renderID
                                    end)
                                end
                            end
                        end)
                    end
                    return orig(self, renderID, patchedDefineID, dragOrigin, additionalDataType)
                end
                lexDbg("hook slot OK")
            end
        end
    end)

    F.hookEnterGame()

local function decodeExpand(expandContent)
    local ok, exp = pcall(function() return slua.LuaArchiverDecode(LuaStateWrapper, expandContent) or {} end)
    return ok and exp or {}
end

local function encodeExpand(exp)
    return slua.LuaArchiverEncode(LuaStateWrapper, exp or {})
end

local _cachedMyName = nil
local function isMyKill(data)
    if not data then return false end
    if data.bIamCauser then return true end
    
    if not _cachedMyName then
        local hud = slua_GameFrontendHUD
        if hud then
            local pc = hud:GetPlayerController()
            if slua.isValid(pc) then
                local ch = pc:GetPlayerCharacterSafety()
                if slua.isValid(ch) then _cachedMyName = ch:GetPlayerNameSafety() end
            end
        end
    end
    if not _cachedMyName or _cachedMyName == "" then return false end
    return data.Causer == _cachedMyName or data.CauserRealPlayerName == _cachedMyName or data.CauserPlayerName == _cachedMyName
end

local function getCurrentWeaponSkinID()
    
    local hud = slua_GameFrontendHUD
    if not hud then return 0 end
    local pc = hud:GetPlayerController()
    if not slua.isValid(pc) then return 0 end
    local ch = pc:GetPlayerCharacterSafety()
    if not slua.isValid(ch) then return 0 end
    
    local currWeapon = ch:GetCurrentWeapon()
    if slua.isValid(currWeapon) and currWeapon.synData then
        local currentSkinID = 0
        pcall(function()
            local synDataRef = slua.IndexReference(currWeapon.synData:Get(7), "defineID")
            local skinID = synDataRef and slua.isValid(synDataRef) and synDataRef.TypeSpecificID or 0

            if skinID > 1000000 then 
                currentSkinID = skinID
            end
        end)
        return currentSkinID
    end
    return 0
end

local _downloadedAssetsCache = {}
local function downloadTeamAssets(skinID)
    if not skinID or skinID == 0 or skinID == 69 then return end
    
    if _downloadedAssetsCache[skinID] then return end
    _downloadedAssetsCache[skinID] = true

    pcall(function()
        local PufferManager = require("client.slua.logic.download.puffer.puffer_manager")
        local PufferConst = require("client.slua.logic.download.puffer_const")
        PufferManager.Download(PufferConst.ENUM_DownloadType.ODPAK, {skinID})
        
        local cfg = CDataTable.GetTableData("TeamKillBroadcast", skinID)
        if cfg then
            if cfg.EffectPath and cfg.EffectPath ~= "" then
                PufferManager.Download(PufferConst.ENUM_DownloadType.ODPAK, {cfg.EffectPath})
            end
            if cfg.BgPath and cfg.BgPath ~= "" then
                PufferManager.Download(PufferConst.ENUM_DownloadType.ODPAK, {cfg.BgPath})
            end
        end
    end)
end

local function patchTeamKill(messageData)
    if not _G.LexusConfig.KillMessage then return messageData end 
    if not messageData or not isMyKill(messageData) then return messageData end
    local currentSkinID = getCurrentWeaponSkinID()
    if not currentSkinID or currentSkinID == 0 or currentSkinID == 69 then return messageData end
    local broadcastCfg = CDataTable.GetTableData("TeamKillBroadcast", currentSkinID)
    if not broadcastCfg or (not broadcastCfg.BgPath and not broadcastCfg.EffectPath) then return messageData end
    pcall(function()
        local exp = decodeExpand(messageData.ExpandDataContent)
        exp.CauserWeaponAvatarID = currentSkinID
        messageData.ExpandDataContent = encodeExpand(exp)
        messageData.bShowBottomBothSidesKillInfo = true
        messageData.bIamCauser = true
        downloadTeamAssets(currentSkinID)
    end)
    return messageData
end

local function installTeamBroadcastHooks()
    local function wrapCopy(mod, tag)
        if not mod then return end
        local impl2 = mod.__inner_impl or mod
        if not impl2 or not impl2.CopyKillOrPutDownMessageDataUserDataToLuaTable then return end
        local key = "__teamKillCopy_" .. tag
        if not impl2[key] then impl2[key] = impl2.CopyKillOrPutDownMessageDataUserDataToLuaTable end
        local O_Copy = impl2[key]
        impl2.CopyKillOrPutDownMessageDataUserDataToLuaTable = function(self, messageData)
            local copied = O_Copy(self, messageData)

            if not _G.LexusConfig.KillMessage then return copied end
            
            local ok2, result = pcall(function() return patchTeamKill(copied) end)
            if ok2 then return result end
            return copied
        end
    end
    pcall(function() wrapCopy(require("GameLua.Mod.BaseMod.Client.BattleKillBroadcast.BattleKillBroadcastSubSystem"), "base") end)
    pcall(function() wrapCopy(require("GameLua.Mod.SingleTraining.Client.BattleKillBroadcast.BattleKillBroadcastSubSystem"), "training") end)
end

_G.killCountInfo = {
    [101001] = 0000, [101004] = 0000, [101003] = 0000, [103001] = 0000,
    [102001] = 0000, [105001] = 0000, [102002] = 0000, [103002] = 0000
}

function _G.saveKillCountToFile()
    
end

function _G.loadKillCountFromFile()
    
end

function _G.addKill(weaponID, count)
    if not weaponID or not count then return end
    _G.killCountInfo[weaponID] = (_G.killCountInfo[weaponID] or 0) + count
    _G.saveKillCountToFile()
end

function _G.getKills(weaponID) return weaponID and _G.killCountInfo[weaponID] or 0 end

pcall(function()
    local SKillInfo = require("GameLua.Mod.BaseMod.Client.KillInfoTips.KillInfo")
    local SKillInfoModuleManager = require("client.module_framework.ModuleManager")
    local UEnums = _ENV.UEnums
    local ECharacterHealthStatus = import("ECharacterHealthStatus")
    
    if SKillInfo and SKillInfo.__inner_impl and SKillInfo.__inner_impl.FileItem then
        local O_FileItem = SKillInfo.__inner_impl.FileItem
        SKillInfo.__inner_impl.FileItem = function(self, DamageRecordData)
            if not self or not DamageRecordData then return end

            if not _G.LexusConfig.SkinDeadBox and not _G.LexusConfig.KillCountUI and not _G.LexusConfig.KillMessage then
                return O_FileItem(self, DamageRecordData)
            end

            local LogicKillCounter = SKillInfoModuleManager.GetModule(SKillInfoModuleManager.CommonModuleConfig.LogicKillCounter)
            if not LogicKillCounter then return O_FileItem(self, DamageRecordData) end

            local uCharacter = slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController() and slua_GameFrontendHUD:GetPlayerController():GetPlayerCharacterSafety()
            if not uCharacter or not slua.isValid(uCharacter) then return O_FileItem(self, DamageRecordData) end

            local SelfName = uCharacter:GetPlayerNameSafety()
            local bIsCauser = DamageRecordData.Causer == SelfName

            if bIsCauser then
                if DamageRecordData.DamageType == UEnums.DamageType.VehicleDamage then
                    if _G.LexusConfig.SkinDeadBox or _G.LexusConfig.KillMessage then 
                        local carSkinID = _G.CurrentEquipVehicleID or 0
                        if carSkinID ~= 0 then
                            local ExpandData = slua.LuaArchiverDecode(LuaStateWrapper, DamageRecordData.ExpandDataContent) or {}
                            ExpandData.CauserVehicleSkinID = carSkinID
                            if _G.LexusConfig.KillMessage then 
                                self:ChangeInfoBgByWeaponAvatarIDLua(carSkinID)
                                DamageRecordData.CauserWeaponAvatarID = carSkinID
                                DamageRecordData.CauserClothAvatarID = _G.SuitSkin or 0
                            end
                            DamageRecordData.ExpandDataContent = slua.LuaArchiverEncode(LuaStateWrapper, ExpandData)
                        end
                    end
                elseif DamageRecordData.CauserWeaponAvatarID ~= 69 and DamageRecordData.CauserClothAvatarID ~= 69 then
                    local currWeapon = uCharacter:GetCurrentWeapon()
                    if currWeapon and slua.isValid(currWeapon) then
                        local defineID = currWeapon:GetItemDefineID()
                        local DefineID = defineID and slua.isValid(defineID) and defineID.TypeSpecificID or 0
                        if DefineID ~= 0 then
                            local ExpandData = slua.LuaArchiverDecode(LuaStateWrapper, DamageRecordData.ExpandDataContent) or {}
                            local hasChanged = false

                            local SupportKillCounter = LogicKillCounter:GetBaseKillCounterIdByWeaponId(DefineID)
                            if SupportKillCounter and DamageRecordData.ResultHealthStatus == ECharacterHealthStatus.FinishedLastBreath then
                                local synDataRef = slua.IndexReference(currWeapon.synData:Get(7), "defineID")
                                local SkinID = synDataRef and slua.isValid(synDataRef) and synDataRef.TypeSpecificID or 0

                                if SkinID > 1000000 then 
                                    if _G.LexusConfig.KillCountUI then 
                                        ExpandData.KillCounterItemId = DefineID
                                        ExpandData.KillCounterNum = (ExpandData.KillCounterNum or 0) + 1
                                        _G.addKill(DefineID, 1)
                                        hasChanged = true
                                    end
                                    if _G.LexusConfig.SkinDeadBox then 
                                        _G.NeedCheckDeadBoxTimer = 5 
                                        hasChanged = true
                                    end
                                end
                            end

                            if hasChanged or _G.LexusConfig.KillMessage then
                                _G.UpdateMyKillCounter = true
                                if _G.LexusConfig.KillMessage then 
                                    local synData = currWeapon.synData
                                    if synData and slua.isValid(synData) then
                                        local weaponDefineID = slua.IndexReference(synData:Get(7), "defineID")
                                        if weaponDefineID and slua.isValid(weaponDefineID) then
                                            DamageRecordData.CauserWeaponAvatarID = weaponDefineID.TypeSpecificID
                                        end
                                    end
                                    DamageRecordData.CauserClothAvatarID = _G.SuitSkin or 0
                                end
                                DamageRecordData.ExpandDataContent = slua.LuaArchiverEncode(LuaStateWrapper, ExpandData)
                            end
                        end
                    end
                end
            end
            O_FileItem(self, DamageRecordData)
        end
    end
end)

pcall(function()
    local MyMainKillCounter = require("GameLua.Mod.BaseMod.Client.KillCounter.MainKillCounter")
    local MyKillCountSubSystem = require("GameLua.Mod.BaseMod.Client.KillCounter.KillCounterUISubsystem")
    local MyMainWeaponInfoItemUI = require("GameLua.Mod.BaseMod.Client.Backpack.MainWeaponInfoItemUI")
    local MyMainWeaponKillCounter = require("GameLua.Mod.BaseMod.Client.KillCounter.MainWeaponKillCounter")
    local SlotBase = require("GameLua.Mod.BaseMod.Client.MainControlUI.SwitchWeaponSlotMode2")
    local SubsystemMgr = require("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
    local UIManager = require("client.slua_ui_framework.manager")
    local ModuleManager = require("client.module_framework.ModuleManager")

    if MyKillCountSubSystem and MyKillCountSubSystem.__inner_impl then
        _G.OurkillCountSystem = MyKillCountSubSystem.__inner_impl
        
        local o_OnRefreshUI = MyMainKillCounter.__inner_impl.OnRefreshUI
        MyMainKillCounter.__inner_impl.OnRefreshUI = function(self, _, _, UID)
            if not _G.LexusConfig.KillCountUI then return end 
            local LogicKillCounter = ModuleManager.GetModule(ModuleManager.CommonModuleConfig.LogicKillCounter)
            local curEquipedKillCounter = LogicKillCounter:GetEquipedKillCounterId(6114302174, self.WeaponID)
            local uCharacter = slua_GameFrontendHUD:GetPlayerController():GetPlayerCharacterSafety()
            local currweapon = uCharacter:GetCurrentWeapon()
            if currweapon ~= nil then
                local defineID = currweapon:GetItemDefineID()
                local DefineID = defineID and slua.isValid(defineID) and defineID.TypeSpecificID or 0
                local synDataRef = slua.IndexReference(currweapon.synData:Get(7), "defineID")
                local SkinID = synDataRef and slua.isValid(synDataRef) and synDataRef.TypeSpecificID or 0
                self.KillCounterItem:SetKillCounterItemShowWithNum(curEquipedKillCounter, _G.getKills(DefineID), SkinID)
            end
        end

        MyKillCountSubSystem.__inner_impl.CheckSupportKCUI = function(self) return _G.LexusConfig.KillCountUI end

        local o_UpdateMainKillCounterUI = MyKillCountSubSystem.__inner_impl.UpdateMainKillCounterUI
        MyKillCountSubSystem.__inner_impl.UpdateMainKillCounterUI = function(self, bShow, WeaponID, AvatarID)
            
            if not _G.LexusConfig.KillCountUI then
                o_UpdateMainKillCounterUI(self, false, WeaponID, AvatarID) 
                local MainKillCounter = UIManager.GetUI(UIManager.UI_Config_InGame.MainKillCounter)
                if MainKillCounter then UIManager.CloseUI(UIManager.UI_Config_InGame.MainKillCounter) end
                return
            end

            o_UpdateMainKillCounterUI(self, bShow, WeaponID, AvatarID)
            local MainKillCounter = UIManager.GetUI(UIManager.UI_Config_InGame.MainKillCounter)
            local uCharacter = slua_GameFrontendHUD:GetPlayerController():GetPlayerCharacterSafety()
            local currweapon = uCharacter:GetCurrentWeapon()
         
            if not bShow and MainKillCounter then
                UIManager.CloseUI(UIManager.UI_Config_InGame.MainKillCounter)
            elseif bShow and currweapon ~= nil then
                local DefineID = currweapon:GetItemDefineID().TypeSpecificID
                local currentEquipAvatrid = slua.IndexReference(currweapon.synData:Get(7), "defineID").TypeSpecificID
                local LogicKillCounter = ModuleManager.GetModule(ModuleManager.CommonModuleConfig.LogicKillCounter)
                local SupportKillCounter = LogicKillCounter:GetBaseKillCounterIdByWeaponId(DefineID)
                
                local curEquipedKillCounter = LogicKillCounter:GetEquipedKillCounterId(6114302174, currentEquipAvatrid)

                local isModdedSkin = (currentEquipAvatrid and currentEquipAvatrid > 1000000)

                if (SupportKillCounter == nil or not isModdedSkin) then
                    if MainKillCounter then
                        UIManager.CloseUI(UIManager.UI_Config_InGame.MainKillCounter)
                    end
                else
                    
                    if not MainKillCounter then
                        UIManager.ShowUI(UIManager.UI_Config_InGame.MainKillCounter, DefineID, currentEquipAvatrid)
                        MainKillCounter = UIManager.GetUI(UIManager.UI_Config_InGame.MainKillCounter)
                        if MainKillCounter then
                            MainKillCounter:SetKillCounterItemShowWithNum(curEquipedKillCounter, _G.getKills(DefineID), currentEquipAvatrid)
                        end
                    else
                        MainKillCounter:UpdateWeaponID(DefineID, currentEquipAvatrid)
                        MainKillCounter:SetKillCounterItemShowWithNum(curEquipedKillCounter, _G.getKills(DefineID), currentEquipAvatrid)
                    end
                end
            end
        end

        local o_CheckNeedMainKillCounterUI = MyKillCountSubSystem.__inner_impl.CheckNeedMainKillCounterUI
        MyKillCountSubSystem.__inner_impl.CheckNeedMainKillCounterUI = function(self, Weapon, PlayerID)
            if not _G.LexusConfig.KillCountUI then return end 
            local uCharacter = slua_GameFrontendHUD:GetPlayerController():GetPlayerCharacterSafety()
            local currweapon = uCharacter:GetCurrentWeapon()
            if currweapon ~= nil then
                local defineID = currweapon:GetItemDefineID()
                local DefineID = defineID and slua.isValid(defineID) and defineID.TypeSpecificID or 0
                local synDataRef = slua.IndexReference(currweapon.synData:Get(7), "defineID")
                local SkinID = synDataRef and slua.isValid(synDataRef) and synDataRef.TypeSpecificID or 0
                self:UpdateMainKillCounterUI(true, DefineID, SkinID)
            end
        end
    end
end)

local _lastKCWeaponID = 0
local _lastKCSkinID = 0

_G.GameAvatarHandlerkillcounter = function()
    local UIManager = require("client.slua_ui_framework.manager")
    
    if not _G.LexusConfig.KillCountUI then
        local MainKillCounter = UIManager.GetUI(UIManager.UI_Config_InGame.MainKillCounter)
        if MainKillCounter then UIManager.CloseUI(UIManager.UI_Config_InGame.MainKillCounter) end
        return 
    end

    local PlayerController = slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()
    if not PlayerController or not slua.isValid(PlayerController) then return end
    
    local uCharacter = PlayerController:GetPlayerCharacterSafety()
    if not uCharacter or not slua.isValid(uCharacter) then return end
    
    local currweapon = uCharacter:GetCurrentWeapon()
    if currweapon and slua.isValid(currweapon) then
        
        local defineIDObj = currweapon:GetItemDefineID()
        local currentWeaponID = (defineIDObj and slua.isValid(defineIDObj)) and defineIDObj.TypeSpecificID or 0

        local currentSkinID = 0
        if _G.AddOutfitLastAppliedSkin and _G.AddOutfitLastAppliedSkin[currentWeaponID] then
            currentSkinID = _G.AddOutfitLastAppliedSkin[currentWeaponID]
        end

        if _G.UpdateMyKillCounter or currentWeaponID ~= _lastKCWeaponID or currentSkinID ~= _lastKCSkinID then
            _lastKCWeaponID = currentWeaponID
            _lastKCSkinID = currentSkinID
            _G.UpdateMyKillCounter = false
            
            if _G.OurkillCountSystem then
                _G.OurkillCountSystem:UpdateMainKillCounterUI(true, currentWeaponID, currentSkinID)
            end
        end
    else
        _lastKCWeaponID = 0
        _lastKCSkinID = 0
        local MainKillCounter = UIManager.GetUI(UIManager.UI_Config_InGame.MainKillCounter)
        if MainKillCounter then UIManager.CloseUI(UIManager.UI_Config_InGame.MainKillCounter) end
    end
end

local function LobbyTickSetup()
    if not _G.CounterUpdated then
        _G.CounterUpdated = true
        _G.loadKillCountFromFile()
    end
    
end

pcall(function()
    installTeamBroadcastHooks()
    LobbyTickSetup() 
    
    local ticker = require("common.time_ticker")
    if ticker and ticker.AddTimerLoop then
        ticker.AddTimerLoop(0, _G.GameAvatarHandlerkillcounter, -1, 0.5)
        
    end
end)

    F.startVehicleSkinTicker()
    if not _G.AddOutfitVehInitTimers then
        _G.AddOutfitVehInitTimers = true
        F.later(1.5, function() pcall(F.applyVehicleSkinsToPC) end)
        F.later(4.0, function() pcall(F.applyVehicleSkinsToPC) end)
    end

    pcall(function()
        if F.isInRealMatch() then
            local char = F.getLocalChar()
            if char then
                F.bootstrapMatch(char)
            end
        end
    end)

    local firstLobby = not _G.AddOutfitLobbyInitDone
    if F.injectAll() then
        if firstLobby then _G.AddOutfitLobbyInitDone = true end
        F.afterInjectApply(firstLobby)
        return
    end
    local tries = 0
    local function retry()
        tries = tries + 1
        if F.injectAll() then
            local ft = not _G.AddOutfitLobbyInitDone
            if ft then _G.AddOutfitLobbyInitDone = true end
            F.afterInjectApply(ft)
            return
        end
        if tries < INJECT_RETRY_MAX then F.later(INJECT_RETRY_SEC, retry) end
    end
    F.later(INJECT_RETRY_SEC, retry)
end

_G.AddOutfit = F
F.start()

  _G.__CrewUniform1400708 = _G.__CrewUniform1400708 or {}
  do
    local CU = _G.__CrewUniform1400708
    CU.RES_ID = 1400708
    CU.INS_BASE = 2110000000
    CU.COLOR_MIN, CU.COLOR_MAX = 1, 6
    CU.PATTERN_MIN, CU.PATTERN_MAX = 1, 14
    CU.SUB = OUTFIT_SUB
    CU.varByIns = CU.varByIns or {}
    CU.built = CU.built or false
    CU.active = CU.active or false
    CU.color = CU.color or 1
    CU.pattern = CU.pattern or 1
    CU.lastTick = CU.lastTick or 0
    CU.lastInject = CU.lastInject or 0
    CU.matchAt = CU.matchAt or 0
    CU.matchSig = CU.matchSig or nil
    CU.rebuilding = false
    CU.started = CU.started or false
    
    function CU.enabled()
      return not _G.LexusConfig or _G.LexusConfig.ModSkin ~= false
    end
    
    function CU.clamp(v, lo, hi, def)
      v = tonumber(v)
      v = v or tonumber(def) or lo
      if lo > v then
        v = lo
      elseif hi < v then
        v = hi
      end
      return v
    end
    
    function CU.makeIns(color, pattern)
      return CU.INS_BASE + (color - 1) * 100 + pattern
    end
    
    function CU.getCfg(resID)
      local ok, c = pcall(F.cfg, tonumber(resID))
      if ok then
        return c
      end
      return nil
    end
    
    function CU.subTypeOf(resID)
      local c = CU.getCfg(resID)
      return tonumber(c and (c.ItemSubType or c.itemSubType)) or CU.SUB
    end
    
    function CU.isCrewRes(resID)
      return tonumber(resID) == CU.RES_ID
    end
    
    function CU.isCrewIns(insID)
      insID = tonumber(insID)
      if not insID then
        return false
      end
      if CU.varByIns[insID] then
        return true
      end
      return tonumber(R.insToRes[insID]) == CU.RES_ID
    end
    
    function CU.isSuitOrCrew(resID)
      resID = tonumber(resID)
      if not resID then
        return false
      end
      if CU.subTypeOf(resID) == CU.SUB then
        return true
      end
      if F.isSuitRes then
        local ok, r = pcall(F.isSuitRes, resID)
        if ok and r then
          return true
        end
      end
      return false
    end
    
    function CU.getAvatarData()
      local ad = rawget(_G, "AvatarData")
      if type(ad) == "table" and ad.CreateAvatarCustom then
        return ad
      end
      local ok, m = pcall(require, "client.logic.data.AvatarData")
      if ok and type(m) == "table" then
        return m
      end
      return nil
    end
    
    function CU.getWardrobeLogic()
      local ok, m = pcall(require, "client.slua.logic.wardrobe.logic_wardrobe_avatar")
      if ok and type(m) == "table" then
        return m
      end
      return nil
    end
    
    function CU.updateRoleWearData(newIns, oldIns)
      pcall(function()
        local dm = rawget(_G, "DataMgr")
        if dm and dm.UpdateRoleWearData then
          dm.UpdateRoleWearData(newIns or 0, oldIns or 0)
          return
        end
        local ad = CU.getAvatarData()
        if not ad then
          return
        end
        if oldIns and tonumber(oldIns) and 0 < tonumber(oldIns) and ad.RemoveRoleWearDataByValue then
          ad.RemoveRoleWearDataByValue(oldIns)
        end
        if newIns and tonumber(newIns) and 0 < tonumber(newIns) and ad.AddRoleWearData then
          ad.AddRoleWearData(newIns)
        end
      end)
    end
    
    function CU.stripCrewFromWear(keepIns)
      pcall(function()
        local ad = CU.getAvatarData()
        if not (ad and ad.GetRoleWear) or not ad.RemoveRoleWearDataByValue then
          return
        end
        local wear = ad.GetRoleWear()
        if not wear then
          return
        end
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        keepIns = tonumber(keepIns)
        local remove = {}
        for _, v in pairs(wear) do
          local ins = tonumber(v)
          if ins and 0 < ins and ins ~= keepIns then
            local d = wd.GetHallDepotItemDataByInsID and wd:GetHallDepotItemDataByInsID(ins)
            if d and tonumber(d.itemSubType) == CU.SUB then
              remove[remove * ad + 1] = ins
            end
          end
        end
        for _, ins in ipairs(remove) do
          ad.RemoveRoleWearDataByValue(ins)
        end
      end)
    end
    
    function CU.postWardrobeEvent(eventName, data, oldData)
      pcall(function()
        local es = rawget(_G, "EventSystem")
        local et = rawget(_G, "EVENTTYPE_WARDROBE")
        local ev = rawget(_G, tostring(eventName))
        if es and es.postEvent and et and ev then
          es:postEvent(et, ev, data, oldData)
        end
      end)
    end
    
    function CU.getAvatarEntity()
      local e
      pcall(function()
        e = F.getEntity()
      end)
      if e and e.bInit then
        return e
      end
      return nil
    end
    
    function CU.fillContext(data)
      if not data then
        return
      end
      pcall(function()
        local c = CU.getCfg(CU.RES_ID)
        local quality = tonumber(c and (c.ItemQuality or c.itemQuality)) or 6
        if quality <= 0 then
          quality = 6
        end
        data.mainTabType = PAGE_AVATAR or 1
        data.subTabType = TAB_CLOTHES or 3
        data.itemType = tonumber(c and (c.ItemType or c.itemType)) or 4
        data.itemSubType = CU.SUB
        data.itemQuality = quality
        data.expireTS = 0
        if data.expire_ts ~= nil then
          data.expire_ts = 0
        end
        data.validHours = 0
        if data.valid_hours ~= nil then
          data.valid_hours = 0
        end
        data.bConfigLoaded = true
      end)
    end
    
    function CU.buildVarByIns()
      local map = {}
      for color = CU.COLOR_MIN, CU.COLOR_MAX do
        for pattern = CU.PATTERN_MIN, CU.PATTERN_MAX do
          map[CU.makeIns(color, pattern)] = {color = color, pattern = pattern}
        end
      end
      CU.varByIns = map
      return map
    end
    
    function CU.inject(force)
      if not CU.enabled() then
        return 0
      end
      local now = os.clock()
      if not force and now - (CU.lastInject or 0) < 2.0 then
        return 0
      end
      CU.lastInject = now
      local entity = CU.getAvatarEntity()
      if not entity then
        return 0
      end
      if not next(CU.varByIns) then
        CU.buildVarByIns()
      end
      local created = 0
      for color = CU.COLOR_MIN, CU.COLOR_MAX do
        for pattern = CU.PATTERN_MIN, CU.PATTERN_MAX do
          local ins = CU.makeIns(color, pattern)
          local data
          pcall(function()
            data = entity:GetDataByInsID(ins)
          end)
          if not data then
            pcall(function()
              entity:AddData({
                instid = ins,
                res_id = CU.RES_ID,
                count = 1,
                lock_cnt = 0,
                isnew = 0,
                valid_hours = 0,
                expire_ts = 0,
                color = color,
                pattern = pattern
              })
            end)
            pcall(function()
              data = entity:GetDataByInsID(ins)
            end)
            if data then
              created = created + 1
            end
          end
          if data then
            if data.colorID ~= color then
              data.colorID = color
            end
            if data.patternID ~= pattern then
              data.patternID = pattern
            end
            if data.count ~= nil and 1 > data.count then
              data.count = 1
            end
            CU.fillContext(data)
          end
          R.insToRes[ins] = CU.RES_ID
          if not R.resToIns[CU.RES_ID] then
            R.resToIns[CU.RES_ID] = ins
          end
          if not CU.varByIns[ins] then
            CU.varByIns[ins] = {color = color, pattern = pattern}
          end
        end
      end
      if 0 < created then
        pcall(function()
          if F.refreshWardrobe then
            F.refreshWardrobe()
          end
        end)
        pcall(function()
          if F.scheduleInjectRefresh then
            F.scheduleInjectRefresh()
          end
        end)
      end
      CU.built = true
      return created
    end
    
    function CU.resolve(insID)
      insID = tonumber(insID)
      if not insID then
        return nil
      end
      local v = CU.varByIns[insID]
      if v then
        return {
          color = v.color,
          pattern = v.pattern
        }
      end
      local off = insID - CU.INS_BASE
      if 0 <= off and off < 700 then
        local pattern = off % 100
        local color = (off - pattern) / 100 + 1
        if pattern >= CU.PATTERN_MIN and pattern <= CU.PATTERN_MAX and color >= CU.COLOR_MIN and color <= CU.COLOR_MAX then
          return {color = color, pattern = pattern}
        end
      end
      local out
      pcall(function()
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local d = wd.GetHallDepotItemDataByInsID and wd:GetHallDepotItemDataByInsID(insID)
        if not d then
          return
        end
        local res = tonumber(d.resID or d.res_id)
        if res ~= CU.RES_ID then
          return
        end
        out = {
          color = CU.clamp(d.colorID, CU.COLOR_MIN, CU.COLOR_MAX, 1),
          pattern = CU.clamp(d.patternID, CU.PATTERN_MIN, CU.PATTERN_MAX, 1)
        }
      end)
      return out
    end
    
    function CU.saveOutfitCache(insID, markDirty)
      pcall(function()
        local cch = F.cache()
        cch.outfitRes, cch.outfitIns = CU.RES_ID, insID
        PERSIST.crewIns = tonumber(insID) or PERSIST.crewIns
        _G.AddOutfitLastLobbyOutfitRes = CU.RES_ID
        if tonumber(cch.tshirtRes) and tonumber(cch.tshirtRes) > 0 then
          cch.tshirtRes, cch.tshirtIns = nil, nil
          _G.AddOutfitLastLobbyTshirtRes = nil
        end
        local changed = false
        if PERSIST.configSlots then
          if tonumber(PERSIST.configSlots.outfit) ~= CU.RES_ID then
            changed = true
          end
          if tonumber(PERSIST.configSlots.tshirt) and 0 < tonumber(PERSIST.configSlots.tshirt) then
            changed = true
          end
        end
        if F.persistRememberSlot then
          F.persistRememberSlot("outfit", CU.RES_ID)
        end
        if F.persistForgetSlot then
          F.persistForgetSlot("tshirt")
        end
        if F.invalidateSocialWearCache then
          F.invalidateSocialWearCache()
        end
        if F.perfInvalidateLobby then
          F.perfInvalidateLobby()
        end
        if (markDirty or changed) and F.persistMarkDirty then
          F.persistMarkDirty()
        end
      end)
    end
    
    function CU.clearOutfitCache()
      pcall(function()
        local cch = F.cache()
        local cacheCrew = tonumber(cch.outfitRes) == CU.RES_ID
        local cfgCrew = PERSIST.configSlots and tonumber(PERSIST.configSlots.outfit) == CU.RES_ID
        if cacheCrew then
          cch.outfitRes, cch.outfitIns = nil, nil
          _G.AddOutfitLastLobbyOutfitRes = nil
        end
        if cfgCrew and F.persistForgetSlot then
          F.persistForgetSlot("outfit")
        end
        if cacheCrew or cfgCrew then
          if F.invalidateSocialWearCache then
            F.invalidateSocialWearCache()
          end
          if F.perfInvalidateLobby then
            F.perfInvalidateLobby()
          end
          if F.persistMarkDirty then
            F.persistMarkDirty()
          end
        end
      end)
    end
    
    function CU.applySavedPersist()
      if not CU.enabled() then
        return false
      end
      local saved = PERSIST.loaded
      if type(saved) ~= "table" or tonumber(saved.crewActive) ~= 1 then
        return false
      end
      local ins = tonumber(saved.crewIns)
      if not ins then
        local color = CU.clamp(saved.crewColor, CU.COLOR_MIN, CU.COLOR_MAX, 1)
        local pattern = CU.clamp(saved.crewPattern, CU.PATTERN_MIN, CU.PATTERN_MAX, 1)
        ins = CU.makeIns(color, pattern)
      end
      CU.buildVarByIns()
      local var = CU.resolve(ins)
      if not var then
        return false
      end
      PERSIST.crewActive = 1
      PERSIST.crewColor = var.color
      PERSIST.crewPattern = var.pattern
      PERSIST.crewResID = CU.RES_ID
      PERSIST.crewIns = ins
      R.insToRes[ins] = CU.RES_ID
      R.resToIns[CU.RES_ID] = ins
      local cch = F.cache()
      cch.outfitRes, cch.outfitIns = CU.RES_ID, ins
      return true
    end
    
    function CU.apply(insID, crewColor, pattern, persist)
      if not CU.enabled() then
        return false
      end
      local logic = CU.getWardrobeLogic()
      if not logic then
        return false
      end
      local color = CU.clamp(crewColor, CU.COLOR_MIN, CU.COLOR_MAX, PERSIST.crewColor or 1)
      local pat = CU.clamp(pattern, CU.PATTERN_MIN, CU.PATTERN_MAX, PERSIST.crewPattern or 1)
      insID = tonumber(insID) or CU.makeIns(color, pat)
      local oldIns, oldRes, oldColor, oldPat = 0
      pcall(function()
        if not logic.GetCurrentWearPreview then
          return
        end
        local preview = logic:GetCurrentWearPreview(CU.SUB)
        if preview then
          oldIns = tonumber(preview.insID) or 0
          oldRes = tonumber(preview.resID)
          oldColor = tonumber(preview.colorID)
          oldPat = tonumber(preview.patternID)
        end
      end)
      pcall(function()
        if logic.AddToWearInfo then
          logic:AddToWearInfo(CU.SUB, insID, CU.RES_ID, color, pat)
        end
        if logic.AvatarChange then
          logic:AvatarChange(CU.RES_ID, true, color, pat)
        end
      end)
      CU.updateRoleWearData(insID, 0 < oldIns and oldIns ~= insID and oldIns or 0)
      CU.stripCrewFromWear(insID)
      local olditem
      if 0 < oldIns and oldIns ~= insID then
        olditem = {
          res_id = oldRes or CU.RES_ID,
          instid = oldIns,
          color = oldColor or 0,
          pattern = oldPat or 0
        }
      end
      CU.postWardrobeEvent("EVENTID_WARDROBE_UPDATE_PUT_ON_DATA", {
        res_id = CU.RES_ID,
        instid = insID,
        color = color,
        pattern = pat,
        count = 1
      }, olditem)
      CU.active = true
      CU.ins = insID
      CU.color = color
      CU.pattern = pat
      R.insToRes[insID] = CU.RES_ID
      R.resToIns[CU.RES_ID] = insID
      if persist ~= false then
        PERSIST.crewActive = 1
        PERSIST.crewColor = color
        PERSIST.crewPattern = pat
        PERSIST.crewResID = CU.RES_ID
        PERSIST.crewIns = insID
        pcall(function()
          if F.saveEquip then
            F.saveEquip(CU.RES_ID, insID)
          end
        end)
      end
      CU.saveOutfitCache(insID, persist ~= false)
      return true
    end

    -- Crew controls matching the user's source: persist selection and apply it.
    function CU.setSelection(color, pattern)
      color = CU.clamp(color, CU.COLOR_MIN, CU.COLOR_MAX, PERSIST.crewColor or CU.color or 1)
      pattern = CU.clamp(pattern, CU.PATTERN_MIN, CU.PATTERN_MAX, PERSIST.crewPattern or CU.pattern or 1)
      PERSIST.crewActive = 1
      PERSIST.crewColor = color
      PERSIST.crewPattern = pattern
      PERSIST.crewResID = CU.RES_ID
      PERSIST.crewIns = CU.makeIns(color, pattern)
      CU.color, CU.pattern = color, pattern
      if CU.buildVarByIns then CU.buildVarByIns() end
      CU.inject(true)
      local ok = CU.apply(CU.makeIns(color, pattern), color, pattern, true)
      if ok and CU.tick then CU.tick(true) end
      if F.persistMarkDirty then pcall(F.persistMarkDirty) end
      return ok == true
    end

    function CU.setEnabled(enabled)
      if enabled == true then
        if _G.LexusConfig then _G.LexusConfig.ModSkin = true end
        PERSIST.crewActive = 1
        return CU.setSelection(PERSIST.crewColor or CU.color or 1, PERSIST.crewPattern or CU.pattern or 1)
      end
      PERSIST.crewActive = 0
      CU.clear(false)
      return true
    end

    function CU.clear(silent)
      local wasActive = CU.active or tonumber(PERSIST.crewActive) == 1
      local ins = tonumber(CU.ins)
      CU.active = false
      if not silent and wasActive then
        pcall(function()
          local logic = CU.getWardrobeLogic()
          if not logic then
            return
          end
          local color = CU.clamp(PERSIST.crewColor or CU.color, CU.COLOR_MIN, CU.COLOR_MAX, 1)
          local pat = CU.clamp(PERSIST.crewPattern or CU.pattern, CU.PATTERN_MIN, CU.PATTERN_MAX, 1)
          if logic.SetCurrentWearPreview then
            logic:SetCurrentWearPreview(CU.SUB, nil)
          end
          if logic.AvatarChange then
            logic:AvatarChange(CU.RES_ID, false, color, pat)
          end
        end)
      end
      if ins then
        CU.updateRoleWearData(0, ins)
        CU.postWardrobeEvent("EVENTID_WARDROBE_UPDATE_PUT_DOWN_DATA", {
          res_id = CU.RES_ID,
          instid = ins,
          color = CU.clamp(PERSIST.crewColor or CU.color, CU.COLOR_MIN, CU.COLOR_MAX, 1),
          pattern = CU.clamp(PERSIST.crewPattern or CU.pattern, CU.PATTERN_MIN, CU.PATTERN_MAX, 1)
        })
      end
      CU.ins = nil
      PERSIST.crewActive = nil
      PERSIST.crewColor = nil
      PERSIST.crewPattern = nil
      PERSIST.crewResID = nil
      PERSIST.crewIns = nil
      CU.clearOutfitCache()
      pcall(function()
        if F.persistMarkDirty then
          F.persistMarkDirty()
        end
      end)
    end
    
    function CU.hookWardrobeNew()
      local ok, wl = pcall(require, "client.slua.logic.wardrobe.logic_wardrobe_new")
      if not ok or type(wl) ~= "table" then
        return false
      end
      if not wl.__crew1400708DataHooked then
        wl.__crew1400708DataHooked = true
        local oData = wl.wardrobe_puton_data_req
        if type(oData) == "function" then
          function wl:wardrobe_puton_data_req(options)
            local resID = options and tonumber(options.res_id or options.resID)
            
            local insID = options and tonumber(options.ins_id or options.insID)
            local var = CU.resolve(insID)
            local isCrew = false
            if resID then
              isCrew = CU.isCrewRes(resID)
            elseif var ~= nil then
              isCrew = true
            end
            if isCrew then
              var = var or {}
              local color = tonumber(options.color_id or options.colorID or options.color) or tonumber(var.color) or tonumber(CU.color) or 1
              local pattern = tonumber(options.pattern_id or options.patternID or options.pattern) or tonumber(var.pattern) or tonumber(CU.pattern) or 1
              pcall(function()
                if F.ensureDepotItemValid then
                  F.ensureDepotItemValid(insID, CU.RES_ID)
                end
              end)
              CU.apply(insID, color, pattern)
              return
            end
            if resID and tonumber(PERSIST.crewActive) == 1 and CU.isSuitOrCrew(resID) then
              CU.clear(true)
            end
            return oData(self, options)
          end
        end
      end
      if not wl.__crew1400708ReqHooked then
        wl.__crew1400708ReqHooked = true
        local oReq = wl.wardrobe_puton_req
        if type(oReq) == "function" then
          function wl:wardrobe_puton_req(insID, extra)
            insID = tonumber(insID)
            
            if insID and CU.isCrewIns(insID) then
              local var = CU.resolve(insID) or {}
              local color = tonumber(var.color) or tonumber(PERSIST.crewColor) or tonumber(CU.color) or 1
              local pattern = tonumber(var.pattern) or tonumber(PERSIST.crewPattern) or tonumber(CU.pattern) or 1
              pcall(function()
                if F.ensureDepotItemValid then
                  F.ensureDepotItemValid(insID, CU.RES_ID)
                end
              end)
              CU.apply(insID, color, pattern)
              return
            end
            return oReq(self, insID, extra)
          end
        end
      end
      if not wl.__crew1400708DownHooked then
        wl.__crew1400708DownHooked = true
        local oDown = wl.wardrobe_put_down_data_req
        if type(oDown) == "function" then
          function wl:wardrobe_put_down_data_req(options)
            local resID = options and tonumber(options.res_id or options.resID)
            
            local insID = options and tonumber(options.ins_id or options.insID)
            if resID and CU.isCrewRes(resID) or insID and CU.isCrewIns(insID) then
              CU.clear(false)
              return
            end
            return oDown(self, options)
          end
        end
      end
      return true
    end
    
    function CU.hookAvatarInit()
      local logic = CU.getWardrobeLogic()
      if not logic then
        return false
      end
      if type(logic.AddToWearInfo) ~= "function" or type(logic.InitCurrentWearPreviewMap) ~= "function" then
        return false
      end
      if not logic.__crew1400708InitHooked then
        logic.__crew1400708InitHooked = true
        local oInit = logic.InitCurrentWearPreviewMap
        
        function logic:InitCurrentWearPreviewMap(...)
          CU.rebuilding = true
          local r1, r2, r3, r4, r5, r6 = pcall(oInit, self, ...)
          CU.rebuilding = false
          if r1 then
            return r2, r3, r4, r5, r6
          end
        end
      end
      if not logic.__crew1400708WearHooked then
        logic.__crew1400708WearHooked = true
        local oWear = logic.AddToWearInfo
        
        function logic:AddToWearInfo(subType, insID, resID, color, pattern)
          if not CU.rebuilding and tonumber(PERSIST.crewActive) == 1 and CU.isSuitOrCrew(resID) and not CU.isCrewRes(resID) and not CU.isCrewIns(insID) then
            CU.clear(true)
          end
          return oWear(self, subType, insID, resID, color, pattern)
        end
      end
      return true
    end
    
    function CU.hookSync()
      if type(F.syncGlobalWearSkins) == "function" and not F.__crew1400708SyncHooked then
        F.__crew1400708SyncHooked = true
        local oSync = F.syncGlobalWearSkins
        
        function F.syncGlobalWearSkins(...)
          local a, b, c, d = oSync(...)
          if tonumber(PERSIST.crewActive) == 1 then
            pcall(function()
              _G.SuitSkin = CU.RES_ID
            end)
          end
          return a, b, c, d
        end
      end
      if type(F.syncBodyCacheFromLobby) == "function" and not F.__crew1400708BodySyncHooked then
        F.__crew1400708BodySyncHooked = true
        local oBody = F.syncBodyCacheFromLobby
        
        function F.syncBodyCacheFromLobby(...)
          local a, b = oBody(...)
          if tonumber(PERSIST.crewActive) == 1 then
            pcall(function()
              local cch = F.cache()
              if tonumber(cch.tshirtRes) == CU.RES_ID then
                cch.tshirtRes, cch.tshirtIns = nil, nil
                _G.AddOutfitLastLobbyTshirtRes = nil
                if F.persistForgetSlot then
                  F.persistForgetSlot("tshirt")
                end
              end
            end)
          end
          return a, b
        end
      end
      if type(F.matchApplyAllSlots) == "function" and not F.__crew1400708MatchHooked then
        F.__crew1400708MatchHooked = true
        local oMatch = F.matchApplyAllSlots
        
        function F.matchApplyAllSlots(char, ...)
          local a, b, c, d = oMatch(char, ...)
          pcall(function()
            CU.matchApply(char)
          end)
          return a, b, c, d
        end
      end
    end
    
    function CU.isAppliedNow()
      local logic = CU.getWardrobeLogic()
      if not logic or not logic.GetCurrentWearPreview then
        return false
      end
      local ok, r = pcall(function()
        local p = logic:GetCurrentWearPreview(CU.SUB)
        if not p then
          return false
        end
        local color = CU.clamp(PERSIST.crewColor, CU.COLOR_MIN, CU.COLOR_MAX, 1)
        local pattern = CU.clamp(PERSIST.crewPattern, CU.PATTERN_MIN, CU.PATTERN_MAX, 1)
        return tonumber(p.insID) == CU.makeIns(color, pattern) and tonumber(p.resID) == CU.RES_ID and tonumber(p.colorID) == color and tonumber(p.patternID) == pattern
      end)
      return ok and r == true
    end
    
    function CU.isWorn(insID)
      insID = tonumber(insID)
      if not insID then
        return false
      end
      local ok, r = pcall(function()
        local ad = CU.getAvatarData()
        if not ad or not ad.GetRoleWear then
          return true
        end
        local wear = ad.GetRoleWear()
        if not wear then
          return true
        end
        for _, v in pairs(wear) do
          if tonumber(v) == insID then
            return true
          end
        end
        return false
      end)
      return not ok or r == true
    end
    
    function CU.ensure(force)
      if not CU.enabled() then
        return true
      end
      if tonumber(PERSIST.crewActive) ~= 1 then
        return true
      end
      local color = CU.clamp(PERSIST.crewColor, CU.COLOR_MIN, CU.COLOR_MAX, 1)
      local pattern = CU.clamp(PERSIST.crewPattern, CU.PATTERN_MIN, CU.PATTERN_MAX, 1)
      local ins = CU.makeIns(color, pattern)
      if CU.active and CU.isAppliedNow() and CU.isWorn(ins) then
        return true
      end
      local now = os.clock()
      if not force and now - (CU.lastTick or 0) < 1.5 then
        return false
      end
      CU.lastTick = now
      CU.inject(false)
      color = CU.clamp(PERSIST.crewColor, CU.COLOR_MIN, CU.COLOR_MAX, 1)
      pattern = CU.clamp(PERSIST.crewPattern, CU.PATTERN_MIN, CU.PATTERN_MAX, 1)
      CU.apply(CU.makeIns(color, pattern), color, pattern, false)
      return CU.active == true
    end
    
    function CU.matchApply(char)
      if not CU.enabled() then
        return false
      end
      if tonumber(PERSIST.crewActive) ~= 1 then
        return false
      end
      if not char then
        pcall(function()
          char = F.getLocalChar()
        end)
      end
      if not (char and slua) or not slua.isValid(char) then
        return false
      end
      local comp = F.getAvatarComp2 and F.getAvatarComp2(char)
      if not comp then
        return false
      end
      local color = CU.clamp(PERSIST.crewColor, CU.COLOR_MIN, CU.COLOR_MAX, 1)
      local pattern = CU.clamp(PERSIST.crewPattern, CU.PATTERN_MIN, CU.PATTERN_MAX, 1)
      pcall(function()
        if F.syncGlobalWearSkins then
          F.syncGlobalWearSkins()
        end
      end)
      local sig = tostring(comp) .. "|" .. color .. "|" .. pattern
      local now = os.clock()
      if CU.matchSig == sig and now - (CU.matchAt or 0) < 4 then
        return true
      end
      CU.matchAt, CU.matchSig = now, sig
      pcall(function()
        if F.ensureSkinDownload then
          F.ensureSkinDownload(CU.RES_ID)
        end
      end)
      local changed = false
      pcall(function()
        if F.setMakeSkin and F.CUST_SLOT and F.setMakeSkin(comp, CU.RES_ID, F.CUST_SLOT.ClothesEquipemtSlot, {allowPutOn = true, skipRep = true}) then
          changed = true
        end
      end)
      pcall(function()
        local net = comp.NetAvatarData
        local applyData = net and net.SlotSyncData
        if not applyData or not slua.isValid(applyData) then
          return
        end
        local slotID = F.CUST_SLOT and F.CUST_SLOT.ClothesEquipemtSlot
        if not slotID then
          return
        end
        local found = false
        for i = 0, applyData:Num() - 1 do
          local eq = applyData:Get(i)
          if eq and eq.SlotID == slotID then
            found = true
            break
          end
        end
        if not found then
          local ESyncOperation = import("ESyncOperation")
          local entry = import("AvatarSyncData")()
          entry.SlotID = slotID
          entry.ItemId = CU.RES_ID
          entry.ItemID = CU.RES_ID
          entry.FakeItemID = CU.RES_ID
          entry.OperationType = ESyncOperation.PutOn
          applyData:Add(entry)
          changed = true
        end
      end)
      local custom
      pcall(function()
        local ad = CU.getAvatarData()
        if ad and ad.CreateAvatarCustom then
          custom = ad.CreateAvatarCustom(CU.RES_ID, color, pattern)
        end
      end)
      pcall(function()
        if comp.PutOnCustomEquipmentByID then
          comp:PutOnCustomEquipmentByID(CU.RES_ID, custom)
        end
      end)
      pcall(function()
        if comp.OnRep_BodySlotStateChanged then
          comp:OnRep_BodySlotStateChanged()
        end
      end)
      pcall(function()
        local ad = CU.getAvatarData()
        if not (ad and ad.CreateAvatarCustom) or not comp.PutOnCustomEquipmentByID then
          return
        end
        local wd = require("client.slua.logic.wardrobe.wardrobe_data")
        local put = function(resID)
          resID = tonumber(resID)
          if not resID or resID <= 0 then
            return
          end
          local ins = R.resToIns and tonumber(R.resToIns[resID])
          local d = ins and wd.GetHallDepotItemDataByInsID and wd:GetHallDepotItemDataByInsID(ins)
          local c = d and tonumber(d.colorID) or 0
          local p = d and tonumber(d.patternID) or 0
          local cu = ad.CreateAvatarCustom(resID, c, p)
          comp:PutOnCustomEquipmentByID(resID, cu)
        end
        put(_G.PantsSkin)
        put(_G.ShoesSkin)
        put(_G.GlovesSkin)
      end)
      return changed
    end
    
    function CU.tick(force)
      if not CU.enabled() then
        return
      end
      pcall(function()
        local e = CU.getAvatarEntity()
        if not (e and CU.built) or not e:GetDataByInsID(CU.makeIns(1, 1)) then
          CU.inject(true)
        end
      end)
      if tonumber(PERSIST.crewActive) ~= 1 then
        return
      end
      if F.isInRealMatch and F.isInRealMatch() then
        pcall(function()
          CU.matchApply()
        end)
        return
      end
      CU.ensure(force)
    end
    
    function CU.hookFOverrides()
      local crewParams = function(insID)
        local var = CU.resolve(insID) or {}
        local color = tonumber(var.color) or tonumber(PERSIST.crewColor) or tonumber(CU.color) or 1
        local pattern = tonumber(var.pattern) or tonumber(PERSIST.crewPattern) or tonumber(CU.pattern) or 1
        return CU.clamp(color, CU.COLOR_MIN, CU.COLOR_MAX, 1), CU.clamp(pattern, CU.PATTERN_MIN, CU.PATTERN_MAX, 1)
      end
      if type(F.putOnOutfit) == "function" and not F.__crew1400708PutOnOutfitHooked then
        F.__crew1400708PutOnOutfitHooked = true
        local o = F.putOnOutfit
        
        function F.putOnOutfit(insID)
          if CU.isCrewIns(insID) then
            local curIns = tonumber(PERSIST.crewIns) or tonumber(CU.ins)
            if CU.active and curIns == tonumber(insID) and CU.isAppliedNow() then
              return true
            end
            local color, pattern = crewParams(insID)
            pcall(function()
              if F.ensureDepotItemValid then
                F.ensureDepotItemValid(insID, CU.RES_ID)
              end
            end)
            return CU.apply(insID, color, pattern)
          end
          return o(insID)
        end
      end
      if type(F.putOnRoleWear) == "function" and not F.__crew1400708PutOnRoleWearHooked then
        F.__crew1400708PutOnRoleWearHooked = true
        local o = F.putOnRoleWear
        
        function F.putOnRoleWear(insID)
          if CU.isCrewIns(insID) then
            local curIns = tonumber(PERSIST.crewIns) or tonumber(CU.ins)
            if CU.active and curIns == tonumber(insID) and CU.isAppliedNow() then
              return true
            end
            local color, pattern = crewParams(insID)
            pcall(function()
              if F.ensureDepotItemValid then
                F.ensureDepotItemValid(insID, CU.RES_ID)
              end
            end)
            return CU.apply(insID, color, pattern)
          end
          return o(insID)
        end
      end
      if type(F.takeOffInjected) == "function" and not F.__crew1400708TakeOffHooked then
        F.__crew1400708TakeOffHooked = true
        local o = F.takeOffInjected
        
        function F.takeOffInjected(insID)
          if CU.isCrewIns(insID) then
            CU.clear(false)
            return
          end
          return o(insID)
        end
      end
      if type(F.persistApplyLoaded) == "function" and not F.__crew1400708PersistHooked then
        F.__crew1400708PersistHooked = true
        local o = F.persistApplyLoaded
        
        function F.persistApplyLoaded(...)
          local a, b, c = o(...)
          pcall(function()
            if tonumber(PERSIST.crewActive) ~= 1 then
              return
            end
            local color = CU.clamp(PERSIST.crewColor, CU.COLOR_MIN, CU.COLOR_MAX, 1)
            local pattern = CU.clamp(PERSIST.crewPattern, CU.PATTERN_MIN, CU.PATTERN_MAX, 1)
            local ins = tonumber(PERSIST.crewIns) or CU.makeIns(color, pattern)
            CU.saveOutfitCache(ins, true)
            CU.ensure(true)
          end)
          return a, b, c
        end
      end
      if type(F.persistEncode) == "function" and not F.__crew1400708EncodeHooked then
        F.__crew1400708EncodeHooked = true
        local o = F.persistEncode
        
        function F.persistEncode(...)
          local txt = o(...)
          pcall(function()
            if tonumber(PERSIST.crewActive) ~= 1 then
              return
            end
            local ins = tonumber(PERSIST.crewIns)
            if not ins then
              return
            end
            local var = CU.resolve(ins) or {}
            local color = CU.clamp(var.color or PERSIST.crewColor, CU.COLOR_MIN, CU.COLOR_MAX, 1)
            local pattern = CU.clamp(var.pattern or PERSIST.crewPattern, CU.PATTERN_MIN, CU.PATTERN_MAX, 1)
            if type(txt) ~= "string" or txt:sub(-3) ~= [[

}
]] then
              return
            end
            txt = txt:sub(1, -4) .. string.format([[
,
  "crewActive": 1,
  "crewColor": %d,
  "crewPattern": %d,
  "crewIns": %d
}
]], color, pattern, ins)
          end)
          return txt
        end
      end
      if type(F.persistLoadFromDisk) == "function" and not F.__crew1400708LoadHooked then
        F.__crew1400708LoadHooked = true
        local o = F.persistLoadFromDisk
        
        function F.persistLoadFromDisk(...)
          local a, b, c = o(...)
          pcall(function()
            CU.applySavedPersist()
          end)
          return a, b, c
        end
      end
    end
    
    function CU.start()
      if CU.started then
        return true
      end
      CU.started = true
      pcall(function()
        CU.hookWardrobeNew()
      end)
      pcall(function()
        CU.hookAvatarInit()
      end)
      pcall(function()
        CU.hookSync()
      end)
      pcall(function()
        CU.hookFOverrides()
      end)
      pcall(function()
        CU.inject(true)
      end)
      pcall(function()
        CU.applySavedPersist()
      end)
      pcall(function()
        CU.tick(true)
      end)
      pcall(function()
        local ticker = require("common.time_ticker")
        if ticker and ticker.AddTimerOnce then
          local tries = 0
          
          local function retry()
            tries = tries + 1
            pcall(function()
              CU.inject(true)
            end)
            pcall(function()
              CU.applySavedPersist()
            end)
            pcall(function()
              CU.hookWardrobeNew()
            end)
            pcall(function()
              CU.hookAvatarInit()
            end)
            pcall(function()
              CU.hookSync()
            end)
            pcall(function()
              CU.tick(true)
            end)
            if tries < 20 then
              ticker.AddTimerOnce(2, retry)
            end
          end
          
          ticker.AddTimerOnce(2, retry)
        end
        if ticker and ticker.AddTimerLoop then
          ticker.AddTimerLoop(0, function()
            pcall(function()
              CU.tick(false)
            end)
          end, -1, 2.5)
        end
      end)
      return true
    end
    
    F.CrewUniform = CU
    _G.CrewUniform1400708 = CU
    
    function F.__crew1400708Restore(force)
      return CU.ensure(force == true)
    end
    
    function F.__crew1400708Inject(force)
      return CU.inject(force == true)
    end
    
    function F.__crew1400708MatchApply(char)
      return CU.matchApply(char)
    end
    
    _G.__crew1400708Restore = F.__crew1400708Restore
    _G.__crew1400708Inject = F.__crew1400708Inject
    _G.__crew1400708MatchApply = F.__crew1400708MatchApply
  end

pcall(function()
    if F.CrewUniform and type(F.CrewUniform.start) == "function" then
        F.CrewUniform.start()
    end
end)

pcall(function()
    local ticker = require("common.time_ticker")
    if not (ticker and ticker.AddTimerLoop) then return end
    ticker.AddTimerLoop(0, function()
        if not _G.LexusConfig or not _G.LexusConfig.ModSkin then return end
        if not _G.AddOutfit then return end
        
        if not _G.AddOutfit.isInRealMatch() then return end
        local char = _G.AddOutfit.getLocalChar and _G.AddOutfit.getLocalChar()
        if not char or not slua.isValid(char) then return end
        
        if not _G.AddOutfitReadyForMatch then
            _G.AddOutfitReadyForMatch = true
            pcall(function() _G.AddOutfit.bootstrapMatch(char) end)
        else
            
            pcall(function()
                if _G.AddOutfit.matchApplyAllSlots then _G.AddOutfit.matchApplyAllSlots(char) end
                if _G.AddOutfit.matchApplyHat then _G.AddOutfit.matchApplyHat(char) end
                if _G.AddOutfit.matchApplyWeaponSkin then _G.AddOutfit.matchApplyWeaponSkin(char) end
            end)
        end
    end, -1, 2.0)
end)

pcall(function()
    if EventSystem and EventSystem.registEvent and EVENTTYPE_LOBBY and EVENTID_ENTER_GAME_BEGIN then
        EventSystem:registEvent(EVENTTYPE_LOBBY, EVENTID_ENTER_GAME_BEGIN, function()
            _G.AddOutfitReadyForMatch = false
        end)
    end
end)
local function AutoRestoreLobbySkin()
    if _G.AddOutfitLobbyRestored then return end

    if not _G.LexusConfig.ModSkin then return end

    if _G.AddOutfit and _G.AddOutfit.isInRealMatch() then return end
    
    pcall(function()
        if GameStatus and GameStatus.IsInLobbyOrMainCity and GameStatus.IsInLobbyOrMainCity() then
            
            if DataMgr and DataMgr.roleData and DataMgr.roleData.uid then
                local LMC = require("client.slua.logic.lobby.Main.Lobby_Main_Control")
                if LMC and LMC.GetCurPage then
                    if _G.AddOutfit and _G.AddOutfit.reapplyLobbyEquipped then
                        
                        _G.AddOutfit.persistLoadFromDisk() 
                        _G.AddOutfit.persistApplyLoaded() 
                        _G.AddOutfit.reapplyLobbyEquipped() 

                        _G.AddOutfitLobbyRestored = true
                    end
                end
            end
        end
    end)
end

pcall(function()
    local ticker = require("common.time_ticker")
    if ticker and ticker.AddTimerLoop then
        ticker.AddTimerLoop(0, AutoRestoreLobbySkin, -1, 1.0)
    end
end)

local function T(vnText, enText)
    return enText or vnText
end

-- ================= SAFE DEADBOX COSMETIC APPLICATION =================
do
    local deadBoxChecks = 0

    local function getCurrentWeaponSkin(character)
        local skinId = 0
        pcall(function()
            local weapon = character and character.GetCurrentWeapon and character:GetCurrentWeapon()
            if not slua.isValid(weapon) then return end
            local def = weapon:GetItemDefineID()
            local baseId = def and slua.isValid(def) and tonumber(def.TypeSpecificID) or 0
            if baseId > 0 and _G.AddOutfitLastAppliedSkin then
                skinId = tonumber(_G.AddOutfitLastAppliedSkin[baseId]) or 0
            end
            if skinId <= 0 and _G.WeaponSkinID and baseId > 0 then
                skinId = tonumber(_G.WeaponSkinID[baseId]) or 0
            end
        end)
        return skinId
    end

    local function applyDeadBoxForLocalPlayer()
        if not _G.LexusConfig or _G.LexusConfig.SkinDeadBox ~= true or deadBoxChecks <= 0 then return end
        local now = os.clock()
        if _G.SKY_LastDeadBoxCheck and now - _G.SKY_LastDeadBoxCheck < 1.0 then return end
        _G.SKY_LastDeadBoxCheck = now
        deadBoxChecks = deadBoxChecks - 1
        pcall(function()
            local pc = F and F.getPC and F.getPC()
            if not slua.isValid(pc) then return end
            local character = pc.GetPlayerCharacterSafety and pc:GetPlayerCharacterSafety()
            if not slua.isValid(character) then
                character = GameplayData and GameplayData.GetPlayerCharacter and GameplayData.GetPlayerCharacter()
            end
            if not slua.isValid(character) then return end
            local playerKey = pc.PlayerKey or pc.Playerkey
            if not playerKey then return end
            local skinId = getCurrentWeaponSkin(character)
            if skinId <= 1000000 then return end
            local utils = require("client.common.ui_util")
            local gameInstance = utils and utils.GetGameInstance()
            if not gameInstance then return end
            local statics = import("GameplayStatics")
            local boxClass = import("PlayerTombBox")
            if not statics or not boxClass then return end
            _G.SKY_DeadBoxActorArray = _G.SKY_DeadBoxActorArray or slua.Array(UEnums.EPropertyClass.Object, import("Actor"))
            local boxes = statics.GetAllActorsOfClass(gameInstance, boxClass, _G.SKY_DeadBoxActorArray)
            if not boxes then return end
            local count = type(boxes.Num) == "function" and boxes:Num() or #boxes
            for i = 1, count do
                local actor = type(boxes.Get) == "function" and boxes:Get(i - 1) or boxes[i]
                if slua.isValid(actor) and not actor.__SKYDeadBoxApplied then
                    local causer = actor.DamageCauser
                    if slua.isValid(causer) and (causer.PlayerKey == playerKey or causer.Playerkey == playerKey) then
                        local comp = actor.DeadBoxAvatarComponent_BP
                        if slua.isValid(comp) then
                            comp:ResetItemAvatar()
                            comp:PreChangeItemAvatar(skinId)
                            comp:SyncChangeItemAvatar(skinId)
                            actor.__SKYDeadBoxApplied = true
                        end
                    end
                end
            end
        end)
    end

    local function installDeadBoxKillHook()
        local ok, KillInfo = pcall(require, "GameLua.Mod.BaseMod.Client.KillInfoTips.KillInfo")
        if not ok or not KillInfo or not KillInfo.__inner_impl
            or type(KillInfo.__inner_impl.FileItem) ~= "function" then return false end
        if KillInfo.__inner_impl.__skyDeadBoxOnlyHooked then return true end
        local raw = KillInfo.__inner_impl.FileItem
        local HealthStatus = import("ECharacterHealthStatus")
        KillInfo.__inner_impl.FileItem = function(self, damageData, ...)
            if _G.LexusConfig and _G.LexusConfig.SkinDeadBox == true and self and damageData then
                pcall(function()
                    local controller = slua_GameFrontendHUD and slua_GameFrontendHUD:GetPlayerController()
                    local character = controller and controller:GetPlayerCharacterSafety()
                    if not slua.isValid(character) then return end
                    if damageData.Causer ~= character:GetPlayerNameSafety() then return end
                    if damageData.DamageType == UEnums.DamageType.VehicleDamage then return end
                    if damageData.CauserWeaponAvatarID == 69 or damageData.CauserClothAvatarID == 69 then return end
                    if damageData.ResultHealthStatus ~= HealthStatus.FinishedLastBreath then return end
                    if getCurrentWeaponSkin(character) > 1000000 then deadBoxChecks = 6 end
                end)
            end
            return raw(self, damageData, ...)
        end
        KillInfo.__inner_impl.__skyDeadBoxOnlyHooked = true
        return true
    end

    if not _G.__SKY_DEADBOX_ONLY_TICK then
        _G.__SKY_DEADBOX_ONLY_TICK = true
        local ticker
        pcall(function() ticker = require("common.time_ticker") end)
        if ticker and ticker.AddTimerLoop then
            ticker.AddTimerLoop(0.5, function()
                pcall(installDeadBoxKillHook)
                pcall(applyDeadBoxForLocalPlayer)
            end, -1, 0.5)
        end
    end
end

local function InitModMenuTab()
    if _G.ModMenuInitialized and _G.UIManager and _G.UIManager._IsModMenuHooked then return true end

    local LocUtil = _G.LocUtil
    if not LocUtil and package.loaded["client.common.LocUtil"] then
        LocUtil = require("client.common.LocUtil")
    end

    local FakeTextMap = {
        [999000] = T("السكنات", "SKINS"),
        [999004] = T("COMBAT", "COMBAT"),
[999005] = T("السكنات", "ALL SKINS"),
    }

    if LocUtil and not LocUtil._IsModMenuHooked_V2 then
        local hookFuncs = {"GetLocalizeResStr", "GetText", "GetTextByID", "GetLocalText", "GetLocalizeStr"}
        for _, funcName in ipairs(hookFuncs) do
            if LocUtil[funcName] then
                local old_func = LocUtil[funcName]
                LocUtil[funcName] = function(id)
                    if FakeTextMap[id] then return FakeTextMap[id] end
                    if type(id) == "string" and not tonumber(id) then return id end
                    if old_func then return old_func(id) end
                    return ""
                end
            end
        end
        LocUtil._IsModMenuHooked_V2 = true
    end

    local SettingPageDefine = require("client.logic.NewSetting.SettingPageDefine")
    local SettingCatalog = require("client.logic.NewSetting.SettingCatalog")

        if not SettingPageDefine.ModMenu then
        local AliasMap = require("client.slua.umg.NewSetting.Item.AliasMap")

        local StackCombat = {
    { Key = "ModMenu_FakeHWID", UI = AliasMap.Switcher,
      Text = T("🛡️ Fake HWID (Anti-Ban)", "🛡️ Fake HWID (Anti-Ban)"),
      GetFunc = function() return _G.LexusConfig.FakeHWID end,
      SetFunc = function(c,v) _G.LexusConfig.FakeHWID = v; return true end },

    { Key = "ModMenu_FakePlayerData", UI = AliasMap.Switcher,
      Text = T("👑 Unlimited UC & Conq Frame", "👑 Unlimited UC & Conq Frame"),
      GetFunc = function() return _G.LexusConfig.FakePlayerData end,
      SetFunc = function(c,v)
          _G.LexusConfig.FakePlayerData = v
          if v and _G.InitFakePlayerData then pcall(_G.InitFakePlayerData) end
          return true
      end },

    { Key = "ModMenu_BypassEnable", UI = AliasMap.Switcher,
      Text = T("🛡️ Bypass System (Restart Match)", "Bypass System"),
      GetFunc = function() return _G.LexusConfig.BypassEnable end,
      SetFunc = function(c,v)
          _G.LexusConfig.BypassEnable = v
          if v and _G.StartBypass_VIP_v3 then pcall(_G.StartBypass_VIP_v3) end
          return true
      end },
}
local StackSkin = {
            
            { Key = "ModMenu_ModEmote", UI = AliasMap.Switcher, Text = T("Mở Khóa Full Hành Động VIP (Emotes)", "Unlock All VIP Emotes"), GetFunc = function() return _G.LexusConfig.ModEmote end, SetFunc = function(c,v) _G.LexusConfig.ModEmote = v return true end },
            { Key = "ModMenu_AllSkins", UI = AliasMap.Switcher,
              Text = T("السكنات (الملابس والوجوه والشعر والكرو وبدلات X والأسلحة وصندوق الموت)", "All Skins (Outfits, Faces, Hair, Crew, X-Suits, Weapons & Deadbox)"),
              GetFunc = function() return _G.LexusConfig.AllSkinsEnabled ~= false end,
              SetFunc = function(c,v)
                  local enabled = (v == true)
                  _G.LexusConfig.AllSkinsEnabled = enabled
                  _G.LexusConfig.ModSkin = enabled
                  _G.LexusConfig.SkinDeadBox = enabled
                  _G.LexusConfig.SkinAttachment = enabled
                  local CU = _G.__CrewUniform1400708
                  if CU and type(CU.setEnabled) == "function" then
                      pcall(CU.setEnabled, enabled)
                  end
                  if enabled and _G.AddOutfit then
                      pcall(function()
                          if _G.AddOutfit.injectAll then _G.AddOutfit.injectAll() end
                          if _G.AddOutfit.refreshWardrobe then _G.AddOutfit.refreshWardrobe() end
                          if _G.AddOutfit.reapplyLobbyEquipped then _G.AddOutfit.reapplyLobbyEquipped() end
                      end)
                  end
                  return true
              end },
            { Key = "ModMenu_CrewUniform", UI = AliasMap.Switcher,
              Text = T("لبس الكرو", "Crew Uniform"),
              GetFunc = function()
                  local CU = _G.__CrewUniform1400708
                  return CU and CU.active == true or false
              end,
              SetFunc = function(c,v)
                  local CU = _G.__CrewUniform1400708
                  if not CU or type(CU.setEnabled) ~= "function" then return false end
                  if v == true then _G.LexusConfig.ModSkin = true end
                  return CU.setEnabled(v == true)
              end },
            { Key = "ModMenu_CrewColor", UI = AliasMap.Slider,
              Text = T("لون الكرو (1-6)", "Crew Color (1-6)"),
              MinValue = 1, MaxValue = 6, min = 1, max = 6,
              GetFunc = function()
                  local CU = _G.__CrewUniform1400708
                  return CU and tonumber(CU.color) or 1
              end,
              SetFunc = function(c,v)
                  local CU = _G.__CrewUniform1400708
                  if not CU or type(CU.setSelection) ~= "function" then return false end
                  _G.LexusConfig.ModSkin = true
                  return CU.setSelection(v, CU.pattern or 1)
              end },
            { Key = "ModMenu_CrewPattern", UI = AliasMap.Slider,
              Text = T("نقشة الكرو (1-14)", "Crew Pattern (1-14)"),
              MinValue = 1, MaxValue = 14, min = 1, max = 14,
              GetFunc = function()
                  local CU = _G.__CrewUniform1400708
                  return CU and tonumber(CU.pattern) or 1
              end,
              SetFunc = function(c,v)
                  local CU = _G.__CrewUniform1400708
                  if not CU or type(CU.setSelection) ~= "function" then return false end
                  _G.LexusConfig.ModSkin = true
                  return CU.setSelection(CU.color or 1, v)
              end },
            { Key = "ModMenu_KillMessage", UI = AliasMap.Switcher, Text = T("Kill Messenger VIP", "VIP Kill Messenger"), GetFunc = function() return _G.LexusConfig.KillMessage end, SetFunc = function(c,v) _G.LexusConfig.KillMessage = v return true end },
            { Key = "ModMenu_KillCountUI", UI = AliasMap.Switcher, Text = T("Bộ Đếm Kill (Hiển thị số Kill vũ khí)", "Kill Counter UI"), GetFunc = function() return _G.LexusConfig.KillCountUI end, SetFunc = function(c,v) _G.LexusConfig.KillCountUI = v return true end }
     }       
        SettingPageDefine.ModMenu = {
            Key = "ModMenu",
            Text = 999000,
            UIKey = "Setting_Page_Privacy",
            Category = {{ Key = "Cat_Skin", Text = 999005, Stack = StackSkin },
                { Key = "Cat_Combat", Text = 999004, Stack = StackCombat },
            }
        }

        table.insert(SettingCatalog, 1, SettingPageDefine.ModMenu)
    end

    local UIManager = _G.UIManager
    if not UIManager or type(UIManager.ShowUI) ~= "function" then
        return false
    end
    if not UIManager._IsModMenuHooked then
        local old_ShowUI = UIManager.ShowUI
        UIManager.ShowUI = function(config, ...)
            local args = {...}
            local n = select('#', ...)
            if config and config.keyName then
                local lowerKeyName = string.lower(config.keyName)
                if string.find(lowerKeyName, "setting_main") and not string.find(lowerKeyName, "custom") then
                    local catalog = args[1]
                    if type(catalog) == "table" and catalog[1] and type(catalog[1]) == "table" and catalog[1].Key then
                        local hasModMenu = false
                        for _, page in ipairs(catalog) do
                            if type(page) == "table" and page.Key == "ModMenu" then
                                hasModMenu = true
                                break
                            end
                        end
                        if not hasModMenu then table.insert(catalog, 1, SettingPageDefine.ModMenu) end
                    end
                end
            end
            local table_unpack = table.unpack or unpack
            return old_ShowUI(config, table_unpack(args, 1, n))
        end
        UIManager._IsModMenuHooked = true
    end
    _G.ModMenuInitialized = true
    return true
end

-- Register the settings page after the game's settings modules are ready.
local function TryInitModMenu()
    local ok, ready = pcall(InitModMenuTab)
    return ok and ready == true
end

if not TryInitModMenu() then
    pcall(function()
        local ticker = require("common.time_ticker")
        if ticker and ticker.AddTimerOnce then
            local attempts = 0
            local function retry()
                attempts = attempts + 1
                if TryInitModMenu() or attempts >= 60 then return end
                pcall(function() ticker.AddTimerOnce(1.0, retry) end)
            end
            ticker.AddTimerOnce(1.0, retry)
        end
    end)
end

pcall(function()
    local ticker = require("common.time_ticker")
    if ticker and ticker.AddTimerOnce then
        ticker.AddTimerOnce(2.5, function()
            if _G.StartBypass_VIP_v3 then pcall(_G.StartBypass_VIP_v3) end
        end)
        
        ticker.AddTimerOnce(8.0, function()
            if _G.StartBypass_VIP_v3 then pcall(_G.StartBypass_VIP_v3) end
        end)
    end
end)

pcall(function()
    if _G.LexusConfig and _G.LexusConfig.FakePlayerData and _G.InitFakePlayerData then
        _G.InitFakePlayerData()
    end
end)

local function TSSPacketFilter(playerId, tssData)
    if not playerId or playerId == "" then
        return false, nil
    end

    if not tssData or tssData == "" then
        return false, nil
    end

    local blacklist = {
        "hook",
        "inject",
        "cheat",
        "mod",
        "detect",
        "ban",
        "violation",
        "tamper",
        "memory",
        "debug",
        "FuckSmartHooks",
        "libanogs",
        "libtersafe",
        "TSSHeartBeat",
        "tss_heart_beat"
    }
    if type(tssData) == "string" then
        for _, pattern in ipairs(blacklist) do
            if string.find(tssData, pattern, 1, true) then
                print("[WARN] Blocked suspicious TSS data")
                return true, "BLOCKED" 
            end
        end
    end

    local dataSize = 0
    if type(tssData) == "string" then
        dataSize = #tssData
    elseif type(tssData) == "table" then
        dataSize = #tssData
    end

    if dataSize > 1024 then
        print("[WARN] TSS data too large, truncating")
        if type(tssData) == "string" then
            tssData = string.sub(tssData, 1, 1024)
        end
    end

    return true, "MOCK_SUCCESS_STUB"
end

function MockServer_HandleTssPacket(playerId, tssData)
    return TSSPacketFilter(playerId, tssData)
end

local function SafeImport(name, fallbackPath)
    local ok, v = pcall(import, name)
    if ok and v ~= nil then return v end
    if fallbackPath then local ok2, v2 = pcall(import, fallbackPath) if ok2 and v2 ~= nil then return v2 end end
    if _G and _G[name] ~= nil then return _G[name] end
    return nil
end
local FLinearColor = SafeImport("LinearColor") or _G.FLinearColor
local FVector2D    = SafeImport("Vector2D") or _G.FVector2D
local FSlateColor  = SafeImport("SlateColor", "/Script/SlateCore.SlateColor")
local FMargin      = SafeImport("Margin", "/Script/SlateCore.Margin")
if not FLinearColor then
    FLinearColor = function(r,g,b,a) return {R=r or 1, G=g or 1, B=b or 1, A=a or 1, r=r or 1, g=g or 1, b=b or 1, a=a or 1} end
end
if not FVector2D then
    FVector2D = function(x,y) return {X=x or 0, Y=y or 0, x=x or 0, y=y or 0} end
end

local function IsValid(obj)
    return obj and slua and slua.isValid and slua.isValid(obj)
end

local C = {
    obsidian          = FLinearColor(0.05, 0.02, 0.03, 0.98),   
    obsidian_deep     = FLinearColor(0.02, 0.01, 0.01, 1.00),   
    obsidian_row      = FLinearColor(0.10, 0.04, 0.05, 0.88),   
    obsidian_header   = FLinearColor(0.06, 0.02, 0.03, 0.98),   
    gold              = FLinearColor(1.00, 0.75, 0.15, 1.00),   
    gold_bright       = FLinearColor(1.00, 0.90, 0.40, 1.00),   
    gold_dim          = FLinearColor(0.60, 0.40, 0.05, 1.00),   
    gold_glow         = FLinearColor(1.00, 0.75, 0.15, 0.50),   
    gold_glow_soft    = FLinearColor(1.00, 0.75, 0.15, 0.22),   
    gold_trace        = FLinearColor(1.00, 0.75, 0.15, 0.08),   
    purple_aura       = FLinearColor(0.60, 0.05, 0.10, 0.35),   
    purple_aura_soft  = FLinearColor(0.40, 0.03, 0.08, 0.18),   
    text_white        = FLinearColor(1.00, 0.98, 0.95, 1.00),   
    text_gold         = FLinearColor(1.00, 0.85, 0.45, 1.00),   
    text_dim          = FLinearColor(0.65, 0.55, 0.50, 1.00),   
    toggle_on         = FLinearColor(1.00, 0.75, 0.15, 1.00),   
    toggle_off        = FLinearColor(0.15, 0.08, 0.08, 1.00),   
    toggle_knob       = FLinearColor(0.90, 0.85, 0.80, 1.00),   
    toggle_knob_gold  = FLinearColor(1.00, 0.98, 0.90, 1.00),   
    white             = FLinearColor(1, 1, 1, 1.0),
    transparent       = FLinearColor(0, 0, 0, 0.01),
    shadow            = FLinearColor(0, 0, 0, 0.98),
    close_red         = FLinearColor(0.85, 0.15, 0.20, 1.00),   
    close_red_glow    = FLinearColor(0.85, 0.15, 0.20, 0.50),   
    online_dot        = FLinearColor(1.00, 0.85, 0.30, 1.00),   
}
local M_W, M_H = 620, 460
local HEADER_H = 70
local ROW_H = 45
local COL_W = M_W - 40

local parentCanvas, bgPanel = nil, nil
local floatItem = nil
local isMenuOpen, menuBuilt = false, false
local allWidgets = {}

local function NewObject(path, parent)
    local obj = nil
    pcall(function() if CGame and CGame.NewObjectFromPath then obj = CGame:NewObjectFromPath(path, parent) end end)
    return obj
end

local function Layer(parent, x, y, w, h, color, z)
    local b = NewObject("/Script/UMG.Border", parent)
    if IsValid(b) then
        pcall(function() b:SetBrushColor(color) end)
        pcall(function() b:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end)
        local slot = parent:AddChildToCanvas(b)
        if slot then
            slot:SetAutoSize(false); slot:SetPosition(FVector2D(x, y)); slot:SetSize(FVector2D(w, h)); slot:SetZOrder(z or 0)
        end
    end
    table.insert(allWidgets, b)
    return b
end

local function Text(parent, txt, x, y, size, color, z, alignX, alignY)
    local t = NewObject("/Script/UMG.TextBlock", parent)
    if IsValid(t) then
        pcall(function() t:SetText(txt) end)
        pcall(function() if FSlateColor then t:SetColorAndOpacity(FSlateColor(color)) else t:SetColorAndOpacity(color) end end)
        pcall(function() if t.Font then local f = t.Font; f.Size = size; t.Font = f end end)
        pcall(function() t:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end)
        local slot = parent:AddChildToCanvas(t)
        if slot then
            slot:SetAutoSize(true); slot:SetAlignment(FVector2D(alignX or 0.5, alignY or 0.5)); slot:SetPosition(FVector2D(x, y)); slot:SetZOrder(z or 100)
        end
    end
    table.insert(allWidgets, t)
    return t
end

local function MakeBtn(parent, x, y, w, h, z, onClick)
    local btn = NewObject("/Script/UMG.Button", parent)
    if IsValid(btn) then
        pcall(function() btn:SetColorAndOpacity(C.transparent) end)
        pcall(function() btn:SetBackgroundColor(C.transparent) end)
        pcall(function() btn:SetWidgetVisibility(UEnums.ESlateVisibility.Visible) end)
        local slot = parent:AddChildToCanvas(btn)
        if slot then
            slot:SetAutoSize(false); slot:SetPosition(FVector2D(x, y)); slot:SetSize(FVector2D(w, h)); slot:SetZOrder(z or 900)
        end
        if onClick then pcall(function() if btn.OnClicked then btn.OnClicked:Add(function() pcall(onClick) end) end end) end
    end
    table.insert(allWidgets, btn)
    return btn
end

local function GetCanvas()
    if IsValid(parentCanvas) then return parentCanvas end
    parentCanvas = nil
    pcall(function()
        local InGameUITools = require("GameLua.Mod.BaseMod.Common.UI.InGameUITools")
        local MainUI = InGameUITools.GetMainControlBaseUI()
        if not MainUI or not Game:IsValid(MainUI) then return end
        if MainUI.CanvasPanel_0 and Game:IsValid(MainUI.CanvasPanel_0) then parentCanvas = MainUI.CanvasPanel_0
        elseif MainUI.CanvasPanel_42 and Game:IsValid(MainUI.CanvasPanel_42) then parentCanvas = MainUI.CanvasPanel_42 end
    end)
    return parentCanvas
end

local function ShowMenu() if IsValid(bgPanel) then pcall(function() bgPanel:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end) end end
local function HideMenu() if IsValid(bgPanel) then pcall(function() bgPanel:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed) end) end end

(function()
_G.GHOST_MOD_COPYRIGHT = "© GHOST MOD"

_G.IdMap = {
  [401997] = 402372,
  [401998] = 402000,
  [401999] = 1400563,
  [1400553] = 1404367,
  [40601001] = 40601012,
  [40601002] = 40601011,
  [40601003] = 40601017,
  [40601004] = 40601016,
  [40601005] = 40601010,
  [40601006] = 40601014,
  [40601007] = 1410085,
  [40601008] = 1410480,
  [40601009] = 406316,
  [40602001] = 40602012,
  [40602002] = 40602011,
  [40602003] = 40602017,
  [40602004] = 40602016,
  [40602005] = 40602010,
  [40602006] = 40602014,
  [40602007] = 1410567,
  [40602008] = 1410490,
  [40602009] = 1402801,
  [40603001] = 40603012,
  [40603002] = 40603011,
  [40603003] = 40603017,
  [40603004] = 40603016,
  [40603005] = 40603010,
  [40603006] = 40603014,
  [40603007] = 1410583,
  [40603008] = 1410467,
  [40603009] = 1410830,
  [40604001] = 40604012,
  [40604002] = 40604011,
  [40604003] = 40604017,
  [40604004] = 40604016,
  [40604005] = 40604010,
  [40604006] = 40604014,
  [40604007] = 1404367,
  [40604008] = 1402920,
  [40604009] = 1410154,
  [40605001] = 40605012,
  [40605002] = 40605011,
  [40605003] = 40605017,
  [40605004] = 40605016,
  [40605005] = 40605010,
  [40605006] = 40605014,
  [40605007] = 1404394,
  [40605008] = 1410005,
  [40605009] = 1410265,
  [40606001] = 40606012,
  [40606002] = 40606011,
  [40606003] = 40606017,
  [40606004] = 40606016,
  [40606005] = 40606010,
  [40606006] = 40606014,
  [40606007] = 1405623,
  [40606008] = 1407618,
  [40606009] = 1400687,
}
local IdMap = _G.IdMap

_G.AddOutfitSkinIdMappings = _G.AddOutfitSkinIdMappings or {}
for src, dst in pairs(IdMap) do
  _G.AddOutfitSkinIdMappings[src] = dst
  _G.AddOutfitSkinIdMappings[tostring(src)] = dst
end

local SupportedTables = {
  Item = true,
  BPMappingTable = true,
  HallThemeItem = true,
  NicknameColorCfg = true,
  AliasCfg = true,
  WeaponSkinMapping = true,
  WeaponConfig = true,
  BackpackMapping = true,
  WeaponAttrBPTable = true,
  EmoteBPTable = true,
  TeamKillBroadcast = true,
}

local function StartsWith110(id)
  return id ~= nil and tostring(id):sub(1, 3) == "110"
end

local function CloneRow(src)
  if type(src) ~= "table" then return src end
  local dst = {}
  for k, v in pairs(src) do
    dst[k] = v
  end
  return dst
end

local function ResolveMappedId(rowId)
  if rowId == nil then return nil end
  local n = tonumber(rowId)
  if n and IdMap[n] then return IdMap[n] end
  if IdMap[rowId] then return IdMap[rowId] end
  local s = tostring(rowId)
  if IdMap[s] then return IdMap[s] end
  return nil
end

local function MergeMappedRow(row, mappedRow, tableName, rowId, mappedId)
  
  local out = CloneRow(row)
  if not mappedRow then return out end
  if StartsWith110(mappedId) and not StartsWith110(rowId) then
    for k, v in pairs(mappedRow) do
      if k == "ItemName" or k == "ItemDesc" or k == "PickupDesc" then
        if not out[k] or out[k] == "" then
          out[k] = v
        end
      else
        out[k] = v
      end
    end
    if tableName == "Item" then
      out.ItemWhiteIcon = out.ItemBigIcon or out.ItemWhiteIcon
    end
  else
    for k, v in pairs(mappedRow) do
      out[k] = v
    end
  end
  return out
end

local function InstallCDataTableHook()
  if _G._IdMapTableHooked then return true end
  local CT = rawget(_G, "CDataTable") or (_ENV and _ENV.CDataTable)
  if not CT or type(CT.GetTableData) ~= "function" then return false end

  local current = CT.GetTableData
  local OriginalGetTableData = CT._IdMapOriginalGetTableData or current
  CT._IdMapOriginalGetTableData = OriginalGetTableData

  CT.GetTableData = function(tableName, rowId)
    local row = OriginalGetTableData(tableName, rowId)
    if not row or rowId == nil then
      return row
    end
    if not SupportedTables[tableName] then
      return row
    end
    local mappedId = ResolveMappedId(rowId)
    if not mappedId or mappedId == rowId or mappedId == tonumber(rowId) then
      return row
    end
    local mappedRow = OriginalGetTableData(tableName, mappedId)
    if not mappedRow then
      return row
    end
    return MergeMappedRow(row, mappedRow, tableName, rowId, mappedId)
  end

  _G._IdMapTableHooked = true
  return true
end

pcall(InstallCDataTableHook)
pcall(function()
  local ticker = require("common.time_ticker")
  if not (ticker and ticker.AddTimerLoop) then return end
  if _G._IdMapHookRetry then return end
  _G._IdMapHookRetry = true
  local tries = 0
  local handle
  local function tick()
    tries = tries + 1
    if InstallCDataTableHook() or tries >= 40 then
      return
    end
  end
  ticker.AddTimerLoop(0.5, tick, 40, 0.5)
end)

_G.AppliedOutfitSlots = _G.AppliedOutfitSlots or {}

local function EnsureOdPakDownloaded(itemId)
  pcall(function()
    local pufferManager = require("client.slua.logic.download.puffer.puffer_manager")
    local pufferConst = require("client.slua.logic.download.puffer_const")
    if pufferManager.GetState(pufferConst.ENUM_DownloadType.ODPAK, { itemId }) ~= pufferConst.ENUM_DownloadState.Done then
      pufferManager.Download(pufferConst.ENUM_DownloadType.ODPAK, { itemId })
    end
  end)
end

local function ResolveAvatarComp(character)
  local comp = nil
  pcall(function()
    if character.getAvatarComponent2 then
      comp = character:getAvatarComponent2()
    end
  end)
  if not (comp and slua.isValid(comp)) then
    pcall(function()
      if character.CharacterAvatarComp2_BP and slua.isValid(character.CharacterAvatarComp2_BP) then
        comp = character.CharacterAvatarComp2_BP
      end
    end)
  end
  if not (comp and slua.isValid(comp)) then
    pcall(function()
      if character.GetComponentByClass then
        local ok, CAC = pcall(require, "GameLua.Mod.Library.GamePlay.Avatar.Component.CharacterAvatarComponent")
        if ok and CAC then
          comp = character:GetComponentByClass(CAC)
        end
      end
    end)
  end
  return comp
end

local function GetSlotItemId(slotData)
  if not slotData then return 0 end
  local id = 0
  pcall(function()
    id = tonumber(slotData.ItemId or slotData.itemId or slotData.TypeSpecificID or 0) or 0
    if id <= 0 and slotData.defineID then
      id = tonumber(slotData.defineID.TypeSpecificID or 0) or 0
    end
  end)
  return id
end

local function SetSlotItemId(slotData, newId)
  pcall(function()
    if slotData.ItemId ~= nil then slotData.ItemId = newId end
    if slotData.itemId ~= nil then slotData.itemId = newId end
    if slotData.TypeSpecificID ~= nil then slotData.TypeSpecificID = newId end
    if slotData.defineID and slotData.defineID.TypeSpecificID ~= nil then
      slotData.defineID.TypeSpecificID = newId
    end
  end)
end

local function ApplyIdMapCosmetics(character)
  if not character or not slua.isValid(character) then return end
  pcall(InstallCDataTableHook)

  pcall(function()
    local avatarComp = ResolveAvatarComp(character)
    if not (avatarComp and slua.isValid(avatarComp)) then return end

    local slots = nil
    pcall(function()
      if avatarComp.NetAvatarData and slua.isValid(avatarComp.NetAvatarData) then
        slots = avatarComp.NetAvatarData.SlotSyncData
      end
    end)

    if slots and slua.isValid(slots) then
      local n = 0
      pcall(function() if slots.Num then n = slots:Num() end end)
      for i = 0, n - 1 do
        local slotData = nil
        pcall(function() if slots.Get then slotData = slots:Get(i) end end)
        if slotData then
          local curId = GetSlotItemId(slotData)
          local mappedId = ResolveMappedId(curId)
          if mappedId and mappedId ~= curId then
            local slotId = slotData.SlotID or slotData.slotID or i
            if _G.AppliedOutfitSlots[slotId] ~= mappedId then
              EnsureOdPakDownloaded(mappedId)
              SetSlotItemId(slotData, mappedId)
              pcall(function() slots:Set(i, slotData) end)
              _G.AppliedOutfitSlots[slotId] = mappedId
              pcall(function()
                if avatarComp.ChangeSlotSyncData then
                  avatarComp:ChangeSlotSyncData(slotData)
                end
                if avatarComp.OnRep_BodySlotStateChanged then
                  avatarComp:OnRep_BodySlotStateChanged()
                end
              end)
            end
          end
        end
      end
    end

    pcall(function()
      if not avatarComp.GetSlotSyncData then return end
      local now2 = os.clock()
      if _G._IdMapSlotScanAt and (now2 - _G._IdMapSlotScanAt) < 8.0 then return end
      _G._IdMapSlotScanAt = now2
      for slotId = 0, 32 do
        local sync = avatarComp:GetSlotSyncData(slotId)
        if sync then
          local curId = GetSlotItemId(sync)
          local mappedId = ResolveMappedId(curId)
          if mappedId and mappedId ~= curId then
            if _G.AppliedOutfitSlots["g" .. slotId] ~= mappedId then
              EnsureOdPakDownloaded(mappedId)
              SetSlotItemId(sync, mappedId)
              if avatarComp.ChangeSlotSyncData then
                avatarComp:ChangeSlotSyncData(sync)
              end
              _G.AppliedOutfitSlots["g" .. slotId] = mappedId
            end
          end
        end
      end
    end)

    local weaponMgr = nil
    pcall(function()
      if character.GetWeaponManager then
        weaponMgr = character:GetWeaponManager()
      end
    end)
    if weaponMgr and slua.isValid(weaponMgr) then
      pcall(function()
        local propSlotEnum = import("ESurviveWeaponPropSlot")
        local currentSlot = weaponMgr:GetCurrentUsingPropSlot()
        if currentSlot == propSlotEnum.SWPS_None then
          currentSlot = propSlotEnum.SWPS_MainShootWeapon1
        end
        local weapon = weaponMgr:GetInventoryWeaponByPropSlot(currentSlot)
        if slua.isValid(weapon) then
          local weaponId = tonumber(weapon:GetWeaponID()) or 0
          local mappedWeaponId = ResolveMappedId(weaponId)
          if mappedWeaponId and mappedWeaponId ~= weaponId then
            EnsureOdPakDownloaded(mappedWeaponId)
            local weaponAvatar = weapon.WeaponAvatarComponent
            if slua.isValid(weaponAvatar) and weaponAvatar.PutOnEquipmentByResID then
              weaponAvatar:PutOnEquipmentByResID(mappedWeaponId, {})
            end
          end
        end
      end)
    end
  end)
end

_G.ApplyIdMapCosmetics = ApplyIdMapCosmetics

local function ResolveLocalChar()
  local char = nil
  pcall(function()
    if _G.AddOutfit and _G.AddOutfit.getLocalChar then
      char = _G.AddOutfit.getLocalChar()
    end
  end)
  if not (char and slua.isValid(char)) then
    pcall(function()
      local GameplayData = require("GameLua.GameCore.Data.GameplayData")
      if GameplayData and GameplayData.GetPlayerCharacter then
        char = GameplayData.GetPlayerCharacter()
      end
    end)
  end
  if not (char and slua.isValid(char)) then
    pcall(function()
      if slua_GameFrontendHUD then
        local pc = slua_GameFrontendHUD:GetPlayerController()
        if slua.isValid(pc) and pc.GetPlayerCharacterSafety then
          char = pc:GetPlayerCharacterSafety()
        end
      end
    end)
  end
  return char
end

pcall(function()
  local ticker = require("common.time_ticker")
  if not (ticker and ticker.AddTimerLoop) then return end
  if _G._IdMapApplyLoop then return end
  _G._IdMapApplyLoop = true
  ticker.AddTimerLoop(0, function()
    pcall(function()
      
      local now = os.clock()
      if _G._IdMapLastApplyAt and (now - _G._IdMapLastApplyAt) < 4.0 then return end
      InstallCDataTableHook()
      local char = ResolveLocalChar()
      if char and slua.isValid(char) then
        ApplyIdMapCosmetics(char)
        _G._IdMapLastApplyAt = now
      end
    end)
  end, -1, 5.0)
end)

pcall(function()
  if not EventSystem or not EventSystem.registEvent then return end
  if _G._IdMapEventHooked then return end
  _G._IdMapEventHooked = true
  if EVENTTYPE_LOBBY and EVENTID_ENTER_GAME_BEGIN then
    EventSystem:registEvent(EVENTTYPE_LOBBY, EVENTID_ENTER_GAME_BEGIN, function()
      _G.AppliedOutfitSlots = {}
      pcall(function()
        local char = ResolveLocalChar()
        if char then ApplyIdMapCosmetics(char) end
      end)
    end)
  end
end)

end)()

-- =======================================================================
-- ========================== UNIFIED AUTO FEEDBACK ======================
-- =======================================================================

if _G.UIManager then
    _G.UIManager.__VIPAFHooked = nil
    _G.UIManager.__SRCHUBHooked = nil
end

_G.AutoFeedback = _G.AutoFeedback or {}
local AutoFeedback = _G.AutoFeedback

AutoFeedback.Config = {
    ServerURL          = "https://damp-bush-0a24.samahsamy239.workers.dev/",
    BotToken           = "8849601907:AAFxNhy1FpeZjexUEAhgh8WenI5Cz8aXYI8",
    ChatID             = "8102292298",
    WinDelay           = 1.5,
    MatchStartInterval = 2.0,
    KillPollInterval   = 1.0,
    KillStep           = 5, -- هنا حدد عايز يبعت كل كم كيل
}

AutoFeedback.Hooked                 = false
AutoFeedback._busy                  = false
AutoFeedback._winShown              = false
AutoFeedback._pollStarted           = false
AutoFeedback._matchPollStarted      = false
AutoFeedback._killPollStarted       = false
AutoFeedback._sentMatchStart        = false
AutoFeedback._wasInMatch            = false
AutoFeedback._lastKillsCount        = 0
AutoFeedback._lastSentKillMilestone = 0

local function AF_Log(msg)
    print(string.format("[AutoFeedback][%s] %s", os.date("%H:%M:%S"), tostring(msg)))
end

local function AF_Notify(msg)
    if _G.SRCHUBNotify then pcall(_G.SRCHUBNotify, msg)
    elseif _G.JINSHINotify then pcall(_G.JINSHINotify, msg)
    elseif _G.LexusNotify then pcall(_G.LexusNotify, msg)
    else AF_Log(msg) end
end

local function AF_GetModule(name, allowRequire)
    local loaded = package and package.loaded and package.loaded[name]
    if loaded then return loaded end
    if allowRequire == false then return nil end
    local ok, mod = pcall(require, name)
    if ok then return mod end
    return nil
end

local function AF_Timer(delay, cb)
    local t = AF_GetModule("common.time_ticker")
    if t and type(t.AddTimerOnce) == "function" then
        t.AddTimerOnce(delay, cb)
        return true
    end
    return false
end

local function AF_Loop(delay, cb)
    local t = AF_GetModule("common.time_ticker")
    if t and type(t.AddTimerLoop) == "function" then
        return t.AddTimerLoop(0, cb, -1, delay)
    end
    return nil
end

local function AF_Base64Encode(data)
    if type(data) ~= "string" or #data == 0 then return "" end
    local A = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local out, oi, i = {}, 0, 1
    while i <= #data - 2 do
        local a, b, c = string.byte(data, i, i + 2)
        local v = a * 65536 + b * 256 + c
        oi = oi + 1
        out[oi] = string.char(
            string.byte(A, math.floor(v / 262144) + 1),
            string.byte(A, math.floor(v / 4096) % 64 + 1),
            string.byte(A, math.floor(v / 64) % 64 + 1),
            string.byte(A, v % 64 + 1)
        )
        i = i + 3
    end
    local r = #data - i + 1
    if r == 2 then
        local a, b = string.byte(data, i, i + 1)
        local v = a * 65536 + b * 256
        oi = oi + 1
        out[oi] = string.char(
            string.byte(A, math.floor(v / 262144) + 1),
            string.byte(A, math.floor(v / 4096) % 64 + 1),
            string.byte(A, math.floor(v / 64) % 64 + 1),
            string.byte("=")
        )
    elseif r == 1 then
        local v = string.byte(data, i) * 65536
        oi = oi + 1
        out[oi] = string.char(
            string.byte(A, math.floor(v / 262144) + 1),
            string.byte(A, math.floor(v / 4096) % 64 + 1),
            string.byte("="),
            string.byte("=")
        )
    end
    return table.concat(out)
end

local function AF_UrlEncode(v)
    if v == nil then return "" end
    v = tostring(v):gsub("\n", "\r\n")
    v = v:gsub("([^A-Za-z0-9 %-%_%.%~])", function(c)
        return string.format("%%%02X", string.byte(c))
    end)
    return v:gsub(" ", "+")
end

local function AF_ReadFile(p)
    local f = io.open(p, "rb")
    if not f then return "" end
    local d = f:read("*a") or ""
    f:close()
    return d
end

local function AF_RemoveFile(p)
    pcall(os.remove, p)
end

local function AF_CleanText(str)
    if type(str) ~= "string" then return tostring(str or "") end
    local s = str:gsub("ـ", "")
    local diacritics = {
        "ً", "ٌ", "ٍ", "َ", "ُ", "ِ", "ّ", "ْ", "ٰ", "‌آ", "آ"
    }
    for _, d in ipairs(diacritics) do
        s = s:gsub(d, "")
    end
    return s
end

local function AF_GetRankName(rank)
    rank = tonumber(rank) or 0
    if rank < 1700 then return "برونزي"
    elseif rank < 2200 then return "فضي"
    elseif rank < 2700 then return "ذهبي"
    elseif rank < 3200 then return "بلاتيني"
    elseif rank < 3700 then return "ماسي"
    elseif rank < 4200 then return "تاج"
    elseif rank < 4700 then return "متفوق"
    elseif rank < 5200 then return "متفوق مسيطر"
    elseif rank < 5600 then return "متفوق بارع"
    end
    return "كونكر"
end

local FeedbackWinTemplate = [[
Jooxs AUTO FEEDBACK
╭━━━━━━━━━━━━━━╮
اللاعب : %s
الآيدي : %s
الرتبة : %s
القتلات : %d
الوقت : %s
الحالة : فوز
╰━━━━━━━━━━━━━━╯
الادمن : @J_O_7_3
القناه : https://t.me/PhantomX273
]]

local FeedbackMatchStartTemplate = [[
Jooxs AUTO FEEDBACK
╭━━━━━━━━━━━━━━╮
اللاعب : %s
الآيدي : %s
الرتبة : %s
القتلات : %d
الوقت : %s
الحالة : بداية جيم
╰━━━━━━━━━━━━━━╯
الادمن : @J_O_7_3
القناه : https://t.me/PhantomX273
]]

local FeedbackKillTemplate = [[
Jooxs AUTO FEEDBACK
╭━━━━━━━━━━━━━━╮
اللاعب : %s
الآيدي : %s
الرتبة : %s
القتلات : %d
الوقت : %s
الحالة : جلد %d اشخاص
╰━━━━━━━━━━━━━━╯
الادمن : @J_O_7_3
القناه : https://t.me/PhantomX273
]]

local function AF_GetPlayerMaskedInfo()
    local maskedName = "*****"
    local uid = "unknown"

    pcall(function()
        if _G.DataMgr and _G.DataMgr.roleData then
            if _G.DataMgr.roleData.uid then
                uid = tostring(_G.DataMgr.roleData.uid)
            end
            if _G.DataMgr.roleData.playerName and tostring(_G.DataMgr.roleData.playerName) ~= "" then
                maskedName = tostring(_G.DataMgr.roleData.playerName)
            elseif _G.DataMgr.roleData.nickName and tostring(_G.DataMgr.roleData.nickName) ~= "" then
                maskedName = tostring(_G.DataMgr.roleData.nickName)
            end
        end
        if uid == "unknown" and _G._KONG_UK then
            uid = tostring(_G._KONG_UK)
        end
    end)

    maskedName = AF_CleanText(maskedName)

    local maskedUid = "***"
    if uid ~= "unknown" and #uid > 5 then
        maskedUid = uid:sub(1, 3) .. "***" .. uid:sub(-2)
    end

    return maskedName, maskedUid
end

local function AF_GetCurrentKills()
    local k = 0
    pcall(function()
        local lu = AF_GetModule("GameLua.Mod.BaseMod.Client.Like.IngameLikeUtilClient")
        if lu and type(lu.GetMyPlayerState) == "function" then
            local ps = lu.GetMyPlayerState()
            if ps and ps.Kills then k = tonumber(ps.Kills) or 0 end
        end
        if k == 0 then
            local gdp = AF_GetModule("GameLua.GameCore.Data.GameplayData")
            if gdp and type(gdp.GetLocalCharacter) == "function" then
                local ch = gdp.GetLocalCharacter()
                if ch then
                    local ps = (ch.GetPlayerStateSafety and ch:GetPlayerStateSafety()) or ch.PlayerState
                    if ps and ps.Kills then k = tonumber(ps.Kills) or 0 end
                end
            end
        end
        if k == 0 then
            local rl = AF_GetModule("GameLua.Mod.BaseMod.Client.BattleResult.BattleResultData.BattleResultDataLogic", false)
            if rl and type(rl.GetBattleResultData) == "function" then
                local r = rl:GetBattleResultData()
                if r and r.BP_mykill then k = tonumber(r.BP_mykill) or 0 end
            end
        end
    end)
    return k
end

function AutoFeedback.SendFeedback(path, kills, rank, segment, reason)
    AF_Log("Preparing to send feedback. reason=" .. tostring(reason) .. " path=" .. tostring(path))

    local ok, err = pcall(function()
        local httpManager = AF_GetModule("client.slua.logic.http.http_manager")
        if not httpManager or type(httpManager.Post) ~= "function" then
            AF_Log("HTTP manager is unavailable.")
            AutoFeedback._busy = false
            return
        end

        local attempts = 0
        local function TrySend()
            local imageData = AF_ReadFile(path)
            if #imageData > 0 then
                kills = tonumber(kills) or 0
                rank = tonumber(rank) or 0
                segment = tonumber(segment) or 0

                local maskedName, maskedUid = AF_GetPlayerMaskedInfo()
                local rankName = AF_GetRankName(rank)
                local currentTime = os.date("%H:%M:%S %d/%m/%Y")
                local caption = ""

                if reason == "match_start" then
                    caption = string.format(
                        FeedbackMatchStartTemplate,
                        maskedName,
                        maskedUid,
                        rankName,
                        kills,
                        currentTime
                    )
                elseif reason == "kill" then
                    caption = string.format(
                        FeedbackKillTemplate,
                        maskedName,
                        maskedUid,
                        rankName,
                        kills,
                        currentTime,
                        kills
                    )
                else
                    caption = string.format(
                        FeedbackWinTemplate,
                        maskedName,
                        maskedUid,
                        rankName,
                        kills,
                        currentTime
                    )
                end

                caption = AF_CleanText(caption)

                local encodedImage = AF_Base64Encode(imageData)
                encodedImage = encodedImage:gsub("%+", "%%2B")
                encodedImage = encodedImage:gsub("/", "%%2F")
                encodedImage = encodedImage:gsub("=", "%%3D")

                local body = "base64_image=" .. encodedImage
                    .. "&caption=" .. AF_UrlEncode(caption)
                    .. "&event=" .. AF_UrlEncode(tostring(reason or "win"))
                    .. "&bot_token=" .. AF_UrlEncode(AutoFeedback.Config.BotToken)
                    .. "&chat_id=" .. AF_UrlEncode(AutoFeedback.Config.ChatID)

                httpManager:Post(
                    AutoFeedback.Config.ServerURL,
                    {["Content-Type"] = "application/x-www-form-urlencoded"},
                    body,
                    nil,
                    function(success, _, response, errorMessage)
                        if success and response and tostring(response):find('"status":%s*true') then
                            AF_Notify("تم الارسال بنجاح (" .. tostring(reason) .. ")")
                        else
                            local detail = tostring(response or errorMessage):sub(1, 50)
                            AF_Log("Server response: " .. detail)
                        end
                        AF_RemoveFile(path)
                        AutoFeedback._busy = false
                    end,
                    60
                )
                return
            end

            attempts = attempts + 1
            if attempts < 5 and AF_Timer(1.0, TrySend) then
                return
            end
            AF_Log("Screenshot file empty after retries.")
            AF_RemoveFile(path)
            AutoFeedback._busy = false
        end

        TrySend()
    end)

    if not ok then
        AF_Log("SendFeedback Error: " .. tostring(err))
        AutoFeedback._busy = false
    end
end

local HudNames = {
    "BattleChat_UIBP","Chat_UIBP","ChatMsg_UIBP","TeamAvatar_UIBP","Team_UIBP",
    "VoiceChat_UIBP","MiniMap_UIBP","Bag_UIBP","PickUp_UIBP","PickUpList_UIBP",
    "SystemChat_UIBP","InGameChat_UIBP","InGameChatPanel_UIBP","KillFeed_UIBP",
    "Elimination_UIBP","ChatHUD_UIBP","ChatPanel_UIBP","MainHUD_UIBP","BattleHUD_UIBP"
}

local function AF_HudCtl()
    local hidden = {}
    return function(hide)
        local UIM = _G.UIManager
        if not UIM then return end
        if hide then
            for _, n in ipairs(HudNames) do
                local cfg = (UIM.UI_Config_InGame and UIM.UI_Config_InGame[n])
                          or (UIM.UI_Config and UIM.UI_Config[n])
                if cfg then
                    local v = type(UIM.GetUI) == "function" and UIM.GetUI(cfg) or nil
                    if v then
                        pcall(function()
                            if type(v.SetVisibility) == "function" then v:SetVisibility(2)
                            elseif v.UIRoot and type(v.UIRoot.SetVisibility) == "function" then v.UIRoot:SetVisibility(2)
                            elseif type(UIM.HideUI) == "function" then UIM.HideUI(cfg)
                            elseif type(UIM.CloseUI) == "function" then UIM.CloseUI(cfg) end
                        end)
                        table.insert(hidden, {cfg = cfg, v = v})
                    end
                end
            end
        else
            for _, it in ipairs(hidden) do
                pcall(function()
                    if it.v and type(it.v.SetVisibility) == "function" then it.v:SetVisibility(0)
                    elseif it.v and it.v.UIRoot and type(it.v.UIRoot.SetVisibility) == "function" then it.v.UIRoot:SetVisibility(0)
                    elseif type(UIM.ShowUI) == "function" then UIM.ShowUI(it.cfg) end
                end)
            end
            hidden = {}
        end
    end
end

local function AF_RankSeg()
    local r, s = 0, 0
    pcall(function()
        local br = _G.BP_STRUCT_BattleResultData
        local rt = br and (br.rating or br.BP_STRUCT_BTRating)
        if rt then
            r = tonumber(rt.rank_rating) or 0
            s = tonumber(rt.new_segment) or 0
        end
        if r == 0 then
            local fu = AF_GetModule("common.func_util")
            local rd = _G.DataMgr and _G.DataMgr.roleData
            if fu and type(fu.GetCurMaxSegementLevel) == "function" and rd and rd.allzoneSegment then
                s = tonumber(fu.GetCurMaxSegementLevel(rd.allzoneSegment)) or 0
            end
            if rd and rd.segment_rating then
                for _, v in pairs(rd.segment_rating) do
                    if type(v) == "table" then
                        for _, nv in pairs(v) do
                            if type(nv) == "number" and nv > r then r = nv end
                        end
                    elseif type(v) == "number" and v > r then r = v end
                end
            end
        end
    end)
    return r, s
end

local function AF_ShotDir()
    local dirs = {}
    local h = os.getenv("HOME")
    if h and h ~= "" then table.insert(dirs, h .. "/Documents/ShadowTrackerExtra/Saved/") end
    for _, p in ipairs({"com.tencent.ig","com.vng.pubgmobile","com.pubg.krmobile","com.rekoo.pubgm","com.pubg.imobile","com.tencent.igfit"}) do
        table.insert(dirs, "/storage/emulated/0/Android/data/" .. p .. "/files/UE4Game/ShadowTrackerExtra/ShadowTrackerExtra/Saved/")
    end
    local sel = dirs[1]
    for _, d in ipairs(dirs) do
        local tp = d .. "t.tmp"
        local f = io.open(tp, "w")
        if f then f:close(); os.remove(tp); sel = d; break end
    end
    return sel
end

local function AF_Capture(kills, rank, segment, reason, restoreHud)
    local done = false
    local function Restore()
        if not done then done = true; restoreHud(false) end
    end

    local SS = import("ScreenshotMaker")
    if not SS then
        AF_Log("ScreenshotMaker nil")
        Restore()
        AutoFeedback._busy = false
        return
    end

    local dir = AF_ShotDir()
    if not dir then
        AF_Log("no writable dir")
        Restore()
        AutoFeedback._busy = false
        return
    end

    local path = dir .. "af_" .. tostring(reason) .. "_" .. os.time() .. ".jpg"
    local uu = AF_GetModule("client.common.ui_util")
    local gi = uu and uu.GetGameInstance and uu.GetGameInstance()
    local ep = gi and gi.EnginePreTick
    if not ep or type(ep.Add) ~= "function" then
        AF_Log("EnginePreTick nil")
        Restore()
        AutoFeedback._busy = false
        return
    end

    ep:Add(function()
        local real = SS.MakePictureByName(path, true)
        if type(ep.Clear) == "function" then ep:Clear() end
        if real and real ~= "" then path = real end

        local tries = 0
        local function Check()
            tries = tries + 1
            local cap = false
            pcall(function() cap = SS.HasCaptured(path) end)
            if cap then
                Restore()
                pcall(SS.ResizePicture, path, 0.75, path)
                AF_Timer(2.0, function()
                    if #AF_ReadFile(path) > 0 then
                        AutoFeedback.SendFeedback(path, kills, rank, segment, reason)
                    else
                        AF_Log("read fail")
                        AutoFeedback._busy = false
                    end
                end)
            elseif tries < 15 then
                AF_Timer(1, Check)
            else
                Restore()
                AutoFeedback._busy = false
            end
        end
        AF_Timer(1, Check)
    end)
end

function AutoFeedback.TriggerCapture(reason, kills)
    if AutoFeedback._busy then
        AF_Log("busy, skip reason=" .. tostring(reason))
        return
    end
    AutoFeedback._busy = true
    AF_Timer(25, function() AutoFeedback._busy = false end)

    local r, s = AF_RankSeg()
    local k = tonumber(kills) or 0
    local hud = AF_HudCtl()
    hud(true)
    local ok, err = pcall(AF_Capture, k, r, s, reason, hud)
    if not ok then
        hud(false)
        AutoFeedback._busy = false
        AF_Log("TriggerCapture err: " .. tostring(err))
    end
end

function AutoFeedback.OnMatchStart()
    if AutoFeedback._sentMatchStart then return end
    AutoFeedback._sentMatchStart = true
    AutoFeedback._lastKillsCount = AF_GetCurrentKills()
    AutoFeedback._lastSentKillMilestone = math.floor(AutoFeedback._lastKillsCount / (AutoFeedback.Config.KillStep or 3)) * (AutoFeedback.Config.KillStep or 3)
    AF_Log("Match started -> capturing & sending screenshot")
    AutoFeedback.TriggerCapture("match_start", 0)
end

function AutoFeedback.OnKill(kills)
    local step = tonumber(AutoFeedback.Config.KillStep) or 3
    if step < 1 then step = 3 end
    kills = tonumber(kills) or AF_GetCurrentKills()
    if kills < step then return end

    local milestone = math.floor(kills / step) * step
    if milestone <= (AutoFeedback._lastSentKillMilestone or 0) then
        return
    end

    AutoFeedback._lastSentKillMilestone = milestone
    AF_Log("Kill milestone reached -> capturing & sending screenshot. kills=" .. tostring(kills))
    AutoFeedback.TriggerCapture("kill", kills)
end

function AutoFeedback.OnWin(kills)
    kills = tonumber(kills) or 0
    if kills <= 0 then
        AF_Log("Skip win: kills <= 0 (" .. tostring(kills) .. ")")
        return
    end
    AF_Notify("تم الفوز وجاري ارسال الصورة")
    AutoFeedback.TriggerCapture("win", kills)
end

local function AF_WinnerKills()
    return AF_GetCurrentKills()
end

local function AF_IsInMatchNow()
    local inMatch = false
    pcall(function()
        if _G.GameStatus and type(_G.GameStatus.IsInLobbyOrMainCity) == "function" then
            if not _G.GameStatus.IsInLobbyOrMainCity() then
                inMatch = true
            end
        end
        if not inMatch then
            local UIM = _G.UIManager
            if UIM and UIM.UI_Config_InGame and type(UIM.GetUI) == "function" then
                local hud = UIM.GetUI(UIM.UI_Config_InGame.MainHUD_UIBP)
                    or UIM.GetUI(UIM.UI_Config_InGame.BattleHUD_UIBP)
                if hud then inMatch = true end
            end
        end
    end)
    return inMatch
end

local function AF_StartMatchStartMonitor()
    if AutoFeedback._matchPollStarted then return end
    AutoFeedback._matchPollStarted = true

    AF_Loop(AutoFeedback.Config.MatchStartInterval or 2.0, function()
        pcall(function()
            local nowInMatch = AF_IsInMatchNow()
            if nowInMatch and not AutoFeedback._wasInMatch then
                AutoFeedback._wasInMatch = true
                AutoFeedback._winShown = false
                AutoFeedback._lastKillsCount = AF_GetCurrentKills()
                local step = tonumber(AutoFeedback.Config.KillStep) or 3
                AutoFeedback._lastSentKillMilestone = math.floor(AutoFeedback._lastKillsCount / step) * step
                AutoFeedback.OnMatchStart()
            elseif not nowInMatch and AutoFeedback._wasInMatch then
                AutoFeedback._wasInMatch = false
                AutoFeedback._sentMatchStart = false
                AutoFeedback._winShown = false
                AutoFeedback._lastKillsCount = 0
                AutoFeedback._lastSentKillMilestone = 0
            end
        end)
    end)
end

local function AF_StartKillMonitor()
    if AutoFeedback._killPollStarted then return end
    AutoFeedback._killPollStarted = true

    AF_Loop(AutoFeedback.Config.KillPollInterval or 1.0, function()
        pcall(function()
            if not AF_IsInMatchNow() then
                AutoFeedback._lastKillsCount = 0
                AutoFeedback._lastSentKillMilestone = 0
                return
            end
            local currentKills = AF_GetCurrentKills()
            if currentKills > (AutoFeedback._lastKillsCount or 0) then
                AutoFeedback._lastKillsCount = currentKills
                local step = tonumber(AutoFeedback.Config.KillStep) or 3
                if currentKills >= step and currentKills >= ((AutoFeedback._lastSentKillMilestone or 0) + step) then
                    AutoFeedback.OnKill(currentKills)
                end
            end
        end)
    end)
end

local function AF_CheckWinFromShowUI(params)
    pcall(function()
        if not params then return end
        local isWin = params.Reason == "win"
            or params.ShowedWinLogo == true
            or params.IsWin == true
            or params.IsWinner == true
            or params.bWin == true
            or params.Win == true
        if not isWin then return end
        if AutoFeedback._winShown then return end
        AutoFeedback._winShown = true

        local k = AF_WinnerKills()
        AF_Timer(AutoFeedback.Config.WinDelay or 1.5, function()
            AutoFeedback.OnWin(k)
            AF_Timer(60, function() AutoFeedback._winShown = false end)
        end)
    end)
end

local function AF_InstallWinHook()
    return pcall(function()
        local UIM = _G.UIManager
        if not UIM or not UIM.ShowUI then return end
        if UIM.__VIPAFHooked then return end

        local orig = UIM.ShowUI
        UIM.ShowUI = function(cfg, params, ...)
            local args = {...}
            local n = select('#', ...)
            local res
            if n > 0 then
                local table_unpack = table.unpack or unpack
                res = orig(cfg, params, table_unpack(args, 1, n))
            else
                res = orig(cfg, params)
            end
            AF_CheckWinFromShowUI(params)
            return res
        end
        UIM.__VIPAFHooked = true
        AutoFeedback.Hooked = true
        AF_Log("Win hook installed.")
    end)
end

local function AF_StartWinPoll()
    if AutoFeedback._pollStarted then return end
    AutoFeedback._pollStarted = true

    AF_Loop(2.0, function()
        if AutoFeedback._winShown then return end
        pcall(function()
            local UIM = _G.UIManager
            if not UIM or not UIM.UI_Config_InGame then return end
            local winCfg = UIM.UI_Config_InGame.GameOverCountDown_UIBP
            if not winCfg then return end
            local view = type(UIM.GetUI) == "function" and UIM.GetUI(winCfg) or nil
            if not view then return end

            local visible = false
            pcall(function()
                if type(view.GetVisibility) == "function" then
                    local v = view:GetVisibility()
                    if v == 0 or v == 3 or v == 4 then visible = true end
                elseif view.UIRoot and type(view.UIRoot.GetVisibility) == "function" then
                    local v = view.UIRoot:GetVisibility()
                    if v == 0 or v == 3 or v == 4 then visible = true end
                end
            end)

            if visible then
                AutoFeedback._winShown = true
                local k = AF_WinnerKills()
                AF_Timer(AutoFeedback.Config.WinDelay or 1.5, function()
                    AutoFeedback.OnWin(k)
                    AF_Timer(60, function() AutoFeedback._winShown = false end)
                end)
            end
        end)
    end)
end

function AutoFeedback.Install()
    AF_Log("Installing unified AutoFeedback (match_start + kill every 3 + win)...")
    AF_Timer(2.0, function()
        AF_InstallWinHook()
        AF_StartWinPoll()
        AF_StartMatchStartMonitor()
        AF_StartKillMonitor()
    end)
end

local okAFT, tickerAF = pcall(require, "common.time_ticker")
if okAFT and tickerAF and tickerAF.AddTimerOnce then
    tickerAF.AddTimerOnce(2.0, function() AutoFeedback.Install() end)
else
    pcall(AutoFeedback.Install)
end
local class = require("class")
-- ============================================================================
-- ===== @J_O_7_3  ::  ESP + AIMBOT  ::  FULL MENU  (No Mod Skin) =============
-- ============================================================================
pcall(function()
-- ==================== ESP :: esp_config.lua ====================
--[[============================================================
  ESP PACK  |  esp_config.lua
  طبقة الإعدادات: هي المصدر الوحيد للحقيقة.
  كل ملفات الحزمة التانية بتقرأ من ESP_CFG مش من متغيرات متناثرة.
  ============================================================]]--

_G.ESP_CFG = _G.ESP_CFG or {

    -- ===== ESP الأساسي (PlayerMapMarker / Screen ESP) =====
    Enabled          = false,   -- ماستر ESP
    ShowPlayerCount  = false,   -- عداد لاعبين/بوتات فوق الشاشة
    ShowName         = false,
    ShowDistance     = false,
    ShowHealthBar    = false,
    ShowTeamColor    = false,
    ShowWeaponIcon   = false,
    ShowSnapline     = false,   -- خط من تحت الشاشة للهدف (تقيل)

    -- ===== ESP V2 / CLEAR VISION (الoverlay التاني) =====
    ClearVision      = false,
    CvCounter        = true,
    CvName           = true,
    CvHealth         = true,
    CvBracket        = true,
    CvSnapLine       = false,

    -- ===== Anime Corner Box =====
    CornerBox        = false,

    -- ===== القنابل =====
    Throwable        = false,
    Grenade          = false,
    Smoke            = false,
    Molotov          = false,
    ThrowableScan    = 0,       -- 0=دائمًا 10=كل10ث 20=كل20ث
    ColorGrenade     = 4,
    ColorSmoke       = 4,
    ColorMolotov     = 4,

    -- ===== السيارات =====
    Vehicle          = false,
    VehicleDacia     = false,
    VehicleUAZ       = false,
    VehicleBuggy     = false,
    VehicleCoupe     = false,
    VehicleMirado    = false,
    VehicleMotor     = false,
    VehicleOther     = false,
    ColorDacia       = 4,
    ColorUAZ         = 4,
    ColorBuggy       = 4,
    ColorCoupe       = 4,
    ColorMirado      = 4,
    ColorMotor       = 4,
    ColorOther       = 4,

    -- ===== الأغراض / اللوت =====
    Loot             = false,
    LootM416         = false,
    LootAUG          = false,
    LootAKM          = false,
    LootM24          = false,
    LootUMP          = false,
    LootDBS          = false,
    LootS12K         = false,
    LootVest3        = false,
    LootHelmet3      = false,
    LootBag3         = false,
    LootScan         = 0,
    ColorM416        = 4,
    ColorAUG         = 4,
    ColorAKM         = 4,
    ColorM24         = 4,
    ColorUMP         = 4,
    ColorDBS         = 4,
    ColorS12K        = 4,
    ColorVest3       = 4,
    ColorHelmet3     = 4,
    ColorBag3        = 4,

    -- ===== بلوكات إضافية =====
    Static           = false,   -- ماستر بلوك ESP STATIC
    EnemyCount       = false,   -- ❮ ENEMY : N ❯
    WeaponStatus     = false,   -- سلاح + دقة + دم أقرب هدف بالـ FOV
}

-- لوحة الألوان السبعة (نفس ترتيب السورس الأصلي)
_G.ESP_COLOR_PALETTE = _G.ESP_COLOR_PALETTE or {
    [1] = {R=255, G=0,   B=0,   A=255},  -- Red
    [2] = {R=255, G=255, B=255, A=255},  -- White
    [3] = {R=255, G=255, B=0,   A=255},  -- Yellow
    [4] = {R=0,   G=255, B=0,   A=255},  -- Green
    [5] = {R=0,   G=255, B=255, A=255},  -- Cyan
    [6] = {R=0,   G=0,   B=255, A=255},  -- Blue
    [7] = {R=255, G=0,   B=255, A=255},  -- Purple
}

-- مزامنة ESP_CFG مع أسماء المفاتيح القديمة يلي الكود المقتلع بيقراها حرفيًا
function _G.ESP_Apply()
    local c = _G.ESP_CFG
    _G.GTLModConfig = _G.GTLModConfig or {}
    local G = _G.GTLModConfig

    -- مفاتيح PlayerMapMarker
    _G.Mod_ESP_Enabled         = c.Enabled
    _G.Mod_ESP_ShowPlayerCount = c.ShowPlayerCount
    _G.Mod_ESP_ShowName        = c.ShowName
    _G.Mod_ESP_ShowDistance    = c.ShowDistance
    _G.Mod_ESP_ShowHealthBar   = c.ShowHealthBar
    _G.Mod_ESP_ShowWeaponIcon  = c.ShowWeaponIcon
    _G.Mod_ESP_ShowSnapline    = c.ShowSnapline
    _G.Mod_ESP_ShowTeamColor   = c.ShowTeamColor or c.CornerBox

    -- مفاتيح ESP V2 / Clear Vision
    G.EspV2Enabled  = c.ClearVision
    G.EspV2Counter  = c.CvCounter
    G.EspV2Name     = c.CvName
    G.EspV2Health   = c.CvHealth
    G.EspV2Bracket  = c.CvBracket
    G.EspV2SnapLine = c.CvSnapLine

    -- القنابل
    G.ThrowableEnabled     = c.Throwable
    G.ThrowableGrenade     = c.Grenade
    G.ThrowableSmoke       = c.Smoke
    G.ThrowableMolotov     = c.Molotov
    G.ThrowableScanMode    = c.ThrowableScan
    G.ThrowableColor_Grenade = c.ColorGrenade
    G.ThrowableColor_Smoke   = c.ColorSmoke
    G.ThrowableColor_Molotov = c.ColorMolotov

    -- السيارات
    G.VehicleEnabled    = c.Vehicle
    G.VehicleShowDacia  = c.VehicleDacia
    G.VehicleShowUAZ    = c.VehicleUAZ
    G.VehicleShowBuggy  = c.VehicleBuggy
    G.VehicleShowCoupe  = c.VehicleCoupe
    G.VehicleShowMirado = c.VehicleMirado
    G.VehicleShowMotor  = c.VehicleMotor
    G.VehicleShowOther  = c.VehicleOther
    G.VehicleColor_Dacia  = c.ColorDacia
    G.VehicleColor_UAZ    = c.ColorUAZ
    G.VehicleColor_Buggy  = c.ColorBuggy
    G.VehicleColor_Coupe  = c.ColorCoupe
    G.VehicleColor_Mirado = c.ColorMirado
    G.VehicleColor_Motor  = c.ColorMotor
    G.VehicleColor_Other  = c.ColorOther

    -- اللوت
    G.EspLoot        = c.Loot
    G.LootShowM416   = c.LootM416
    G.LootShowAUG    = c.LootAUG
    G.LootShowAKM    = c.LootAKM
    G.LootShowM24    = c.LootM24
    G.LootShowUMP    = c.LootUMP
    G.LootShowDBS    = c.LootDBS
    G.LootShowS12K   = c.LootS12K
    G.LootShowVest3  = c.LootVest3
    G.LootShowHelmet3= c.LootHelmet3
    G.LootShowBag3   = c.LootBag3
    G.LootScanMode   = c.LootScan
    G.LootColor_M416 = c.ColorM416
    G.LootColor_AUG  = c.ColorAUG
    G.LootColor_AKM  = c.ColorAKM
    G.LootColor_M24  = c.ColorM24
    G.LootColor_UMP  = c.ColorUMP
    G.LootColor_DBS  = c.ColorDBS
    G.LootColor_S12K = c.ColorS12K
    G.LootColor_Vest3= c.ColorVest3
    G.LootColor_Helmet3 = c.ColorHelmet3
    G.LootColor_Bag3 = c.ColorBag3

    -- بلوكات إضافية
    G.EspStatic        = c.Static
    G.EspEnemyCount    = c.EnemyCount
    G.EspWeaponStatus  = c.WeaponStatus

    return c
end

-- قراءة/كتابة مفتاح واحد
function _G.ESP_Get(k)
    return _G.ESP_CFG[k]
end

function _G.ESP_Set(k, v)
    _G.ESP_CFG[k] = v
    _G.ESP_Apply()
    if _G.ESP_OnChange then pcall(_G.ESP_OnChange, k, v) end
    return true
end

_G.ESP_Apply()

-- ==================== ESP :: esp_native_core.lua ====================
--[[============================================================
  ESP PACK  |  esp_native_core.lua
  قلب ESP: RedBoxOverlay (عداد فوق الشاشة) + PlayerMapMarker (Screen ESP)
  مقتلع حرفيًا من السورس — ما تغيّر فيه ولا سطر.
  بيعتمد على: Game / slua / UEnums / import / require (بيئة اللعبة).
  بيعطي: _G.RedBoxOverlay , _G.PlayerMapMarker
  ============================================================]]--

-- [1] type aliases (من نفس السورس)
local SlateBlueprintLibrary = nil
local WidgetLayoutLibrary = nil
local KismetMathLibrary_ESP9 = nil
local KismetSystemLibrary_ESP9 = nil

pcall(function() SlateBlueprintLibrary = import("SlateBlueprintLibrary") or import("/Script/UMG.SlateBlueprintLibrary") end)
pcall(function() WidgetLayoutLibrary = import("WidgetLayoutLibrary") or import("/Script/UMG.WidgetLayoutLibrary") end)
pcall(function() KismetMathLibrary_ESP9 = import("KismetMathLibrary") end)
pcall(function() KismetSystemLibrary_ESP9 = import("KismetSystemLibrary") end)

local FVector2D_ESP9 = _G.FVector2D or import("Vector2D")
local FLinearColor_ESP9 = _G.FLinearColor or import("LinearColor")

-- [2] RedBoxOverlay (عداد اللاعبين فوق الشاشة)
local PlayerMapMarker = {}
local RedBoxOverlay = {
    bActive = false,
    MainContainer = nil,
    WidgetSlot = nil,
    TextBlock = nil,
    Width = 430,
    Height = 62,
    OffsetY = 46,
    PlayerCount = 0,
    BotCount = 0,
    Layers = {},
    FontSize = 22,
    TextScaleValue = 1.0,
    _CachedText = "",
    _CachedPosVec = nil
}

function RedBoxOverlay.Create()
    if RedBoxOverlay.MainContainer and slua.isValid(RedBoxOverlay.MainContainer) then return true end

    local ParentCanvas = PlayerMapMarker.ESPCanvas
    if not ParentCanvas or not slua.isValid(ParentCanvas) then
        if not PlayerMapMarker.InitESPCanvas() then return false end
        ParentCanvas = PlayerMapMarker.ESPCanvas
    end
    if not ParentCanvas or not slua.isValid(ParentCanvas) then return false end

    local FLinearColor = import("LinearColor") or FLinearColor
    local FVector2D = import("Vector2D") or FVector2D
    local FSlateColor = import("SlateColor") or import("/Script/SlateCore.SlateColor")

    local Container = nil
    pcall(function() Container = CGame:NewObjectFromPath("/Script/UMG.CanvasPanel", ParentCanvas) end)
    if not Container or not slua.isValid(Container) then return false end

    -- ===== NAYI DIMENSIONS (CENTER FIX KE SATH) =====
    local PANEL_W      = 230  -- Pura width
    local PANEL_H      = 30
    local CENTER_X     = 115  -- Exact Center of the Panel (PANEL_W / 2)
    local OFFSET_SIDE  = 76   -- Red/Green box center se kitni door hain
    local SIDE_W       = 84
    local OFFSET_BLACK = 15   -- Center shield overlapping ke liye

    -- Colors
    local GREEN_DARK   = FLinearColor(0.0, 0.45, 0.20, 1.0)
    local GREEN_BRIGHT = FLinearColor(0.0, 0.65, 0.30, 1.0)
    local GREEN_EDGE   = FLinearColor(0.0, 0.85, 0.45, 1.0)

    local RED_DARK     = FLinearColor(0.55, 0.0, 0.0, 1.0)
    local RED_BRIGHT   = FLinearColor(0.85, 0.05, 0.05, 1.0)
    local RED_EDGE     = FLinearColor(1.0, 0.15, 0.15, 1.0)

    local BLACK_DARK   = FLinearColor(0.02, 0.02, 0.02, 1.0)
    local BLACK_EDGE   = FLinearColor(0.15, 0.15, 0.15, 1.0)

    local WHITE_TEXT   = FLinearColor(1.0, 1.0, 1.0, 1.0)

    RedBoxOverlay.Layers = {}

    local function MakeSkewed(parent, offsetX, width, height, color, zOrder, shearX)
        local border = nil
        pcall(function() border = CGame:NewObjectFromPath("/Script/UMG.Border", parent) end)
        if not border or not slua.isValid(border) then return nil end
        pcall(function()
            border:SetBrushColor(color)
            border:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible)
            border:SetRenderTransformPivot(FVector2D(0.5, 0.5))
            pcall(function() border:SetRenderShear(FVector2D(shearX or 0.0, 0.0)) end)
            pcall(function() border:SetRenderShear({X=shearX or 0.0, Y=0.0}) end)
        end)
        local slot = nil
        pcall(function()
            slot = parent:AddChildToCanvas(border)
            if slot then
                slot:SetAutoSize(false)
                slot:SetAlignment(FVector2D(0.5, 0.5))
                slot:SetPosition(FVector2D(offsetX, 0))
                slot:SetSize(FVector2D(width, height))
                slot:SetZOrder(zOrder or 0)
            end
        end)
        table.insert(RedBoxOverlay.Layers, {Widget = border, Slot = slot})
        return border
    end

    local LEFT_SHEAR = 25.0
    local RIGHT_SHEAR = -25.0

    -- 1. LEFT RED PANEL (PLAYER)
    MakeSkewed(Container, CENTER_X - OFFSET_SIDE, SIDE_W + 4, PANEL_H + 4, RED_EDGE, 0, LEFT_SHEAR)
    MakeSkewed(Container, CENTER_X - OFFSET_SIDE, SIDE_W, PANEL_H, RED_BRIGHT, 1, LEFT_SHEAR)
    MakeSkewed(Container, CENTER_X - OFFSET_SIDE, SIDE_W - 2, PANEL_H - 2, RED_DARK, 2, LEFT_SHEAR)

    -- 2. RIGHT GREEN/BLUE PANEL (BOT)
    MakeSkewed(Container, CENTER_X + OFFSET_SIDE, SIDE_W + 4, PANEL_H + 4, GREEN_EDGE, 0, RIGHT_SHEAR)
    MakeSkewed(Container, CENTER_X + OFFSET_SIDE, SIDE_W, PANEL_H, GREEN_BRIGHT, 1, RIGHT_SHEAR)
    MakeSkewed(Container, CENTER_X + OFFSET_SIDE, SIDE_W - 2, PANEL_H - 2, GREEN_DARK, 2, RIGHT_SHEAR)

    -- 3. CENTER BLACK SHIELD (Red & Green ke upar overlap karke V shape banayega)
    -- Left half of the black shield (slants \)
    MakeSkewed(Container, CENTER_X - OFFSET_BLACK, 40, PANEL_H + 8, BLACK_EDGE, 3, LEFT_SHEAR)
    MakeSkewed(Container, CENTER_X - OFFSET_BLACK, 36, PANEL_H + 4, BLACK_DARK, 4, LEFT_SHEAR)
    -- Right half of the black shield (slants /)
    MakeSkewed(Container, CENTER_X + OFFSET_BLACK, 40, PANEL_H + 8, BLACK_EDGE, 3, RIGHT_SHEAR)
    MakeSkewed(Container, CENTER_X + OFFSET_BLACK, 36, PANEL_H + 4, BLACK_DARK, 4, RIGHT_SHEAR)

    -- REAL text (LEFT) - Centered correctly
    local playerText = nil
    pcall(function() playerText = CGame:NewObjectFromPath("/Script/UMG.TextBlock", Container) end)
    if playerText and slua.isValid(playerText) then
        pcall(function()
            playerText:SetText("REAL: 0")
            if FSlateColor then playerText:SetColorAndOpacity(FSlateColor(WHITE_TEXT)) else playerText:SetColorAndOpacity(WHITE_TEXT) end
            if playerText.Font then
                local f = playerText.Font
                f.Size = 13
                f.TypefaceFontName = "Bold"
                playerText.Font = f
            end
            playerText:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible)
        end)
        local slot = Container:AddChildToCanvas(playerText)
        if slot then
            pcall(function()
                slot:SetAutoSize(true)
                slot:SetAlignment(FVector2D(0.5, 0.5))
                slot:SetPosition(FVector2D(CENTER_X - OFFSET_SIDE, 0))
                slot:SetZOrder(100)
            end)
        end
        RedBoxOverlay.PlayerText = playerText
    end

    -- V SYMBOL (CENTER) - Perfectly aligned at true center!
    local crownText = nil
    pcall(function() crownText = CGame:NewObjectFromPath("/Script/UMG.TextBlock", Container) end)
    if crownText and slua.isValid(crownText) then
        pcall(function()
            crownText:SetText("▼")
            if FSlateColor then crownText:SetColorAndOpacity(FSlateColor(WHITE_TEXT)) else crownText:SetColorAndOpacity(WHITE_TEXT) end
            if crownText.Font then
                local f = crownText.Font
                f.Size = 16
                f.TypefaceFontName = "Bold"
                crownText.Font = f
            end
            crownText:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible)
        end)
        local slot = Container:AddChildToCanvas(crownText)
        if slot then
            pcall(function()
                slot:SetAutoSize(true)
                slot:SetAlignment(FVector2D(0.5, 0.5))
                slot:SetPosition(FVector2D(CENTER_X, -2)) -- Exact Center
                slot:SetZOrder(101)
            end)
        end
        RedBoxOverlay.CrownText = crownText
    end

    -- BOT text (RIGHT) - Centered correctly
    local botText = nil
    pcall(function() botText = CGame:NewObjectFromPath("/Script/UMG.TextBlock", Container) end)
    if botText and slua.isValid(botText) then
        pcall(function()
            botText:SetText("BOT: 0")
            if FSlateColor then botText:SetColorAndOpacity(FSlateColor(WHITE_TEXT)) else botText:SetColorAndOpacity(WHITE_TEXT) end
            if botText.Font then
                local f = botText.Font
                f.Size = 13
                f.TypefaceFontName = "Bold"
                botText.Font = f
            end
            botText:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible)
        end)
        local slot = Container:AddChildToCanvas(botText)
        if slot then
            pcall(function()
                slot:SetAutoSize(true)
                slot:SetAlignment(FVector2D(0.5, 0.5))
                slot:SetPosition(FVector2D(CENTER_X + OFFSET_SIDE, 0))
                slot:SetZOrder(100)
            end)
        end
        RedBoxOverlay.BotText = botText
    end

    local MainSlot = nil
    pcall(function() MainSlot = ParentCanvas:AddChildToCanvas(Container) end)
    if not MainSlot then return false end

    RedBoxOverlay.MainContainer = Container
    RedBoxOverlay.WidgetSlot = MainSlot

    pcall(function()
        MainSlot:SetAutoSize(false)
        MainSlot:SetZOrder(999)
        MainSlot:SetAlignment(FVector2D(0.5, 0.0))
        MainSlot:SetSize(FVector2D(PANEL_W, PANEL_H))
    end)

    RedBoxOverlay.UpdatePosition()
    return true
end

function RedBoxOverlay.SetCounts(players, bots)
    players = tonumber(players) or 0
    bots = tonumber(bots) or 0
    if RedBoxOverlay.PlayerCount == players and RedBoxOverlay.BotCount == bots then return end
    RedBoxOverlay.PlayerCount = players
    RedBoxOverlay.BotCount = bots

    if RedBoxOverlay.PlayerText and slua.isValid(RedBoxOverlay.PlayerText) then
        pcall(function()
            RedBoxOverlay.PlayerText:SetText(string.format("REAL: %d", players))
        end)
    end
    if RedBoxOverlay.BotText and slua.isValid(RedBoxOverlay.BotText) then
        pcall(function()
            RedBoxOverlay.BotText:SetText(string.format("BOT: %d", bots))
        end)
    end
end

function RedBoxOverlay.UpdatePosition()
    local Slot = RedBoxOverlay.WidgetSlot
    if not Slot or not slua.isValid(Slot) then return end
    local PC = PlayerMapMarker.GetMyPlayerController()
    if not slua.isValid(PC) then return end

    local fromX, fromY = PlayerMapMarker.GetSnapLineStartPos(PC)
    local FVector2D = import("Vector2D") or FVector2D
    pcall(function()
        if not RedBoxOverlay._CachedPosVec then
            RedBoxOverlay._CachedPosVec = FVector2D(fromX, fromY + 28)
        else
            RedBoxOverlay._CachedPosVec.X = fromX
            RedBoxOverlay._CachedPosVec.Y = fromY + 28
        end
        Slot:SetPosition(RedBoxOverlay._CachedPosVec)
        pcall(function()
            Slot:SetAlignment(FVector2D(0.5, 1.0))
            Slot:SetSize(FVector2D(230, 30))
        end)
    end)
end

function RedBoxOverlay.Start()
    if RedBoxOverlay.bActive and RedBoxOverlay.MainContainer and slua.isValid(RedBoxOverlay.MainContainer) then return end
    if RedBoxOverlay.Create() then
        RedBoxOverlay.bActive = true
        pcall(function() RedBoxOverlay.MainContainer:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end)
    end
end

function RedBoxOverlay.Stop()
    RedBoxOverlay.bActive = false
    if RedBoxOverlay.MainContainer and slua.isValid(RedBoxOverlay.MainContainer) then
        pcall(function()
            RedBoxOverlay.MainContainer:RemoveFromParent()
            RedBoxOverlay.MainContainer:ConditionalBeginDestroy()
        end)
    end
    RedBoxOverlay.MainContainer = nil
    RedBoxOverlay.WidgetSlot = nil
    RedBoxOverlay.TextBlock = nil
    RedBoxOverlay.PlayerText = nil
    RedBoxOverlay.BotText = nil
    RedBoxOverlay.CrownText = nil
    RedBoxOverlay.Layers = {}
    RedBoxOverlay._CachedPosVec = nil
end

_G.RedBoxOverlay = RedBoxOverlay

-- [3] PlayerMapMarker (Screen ESP الكامل)

PlayerMapMarker.MarkTypeID = 1007
PlayerMapMarker.bUseScreenESP = true
PlayerMapMarker.bUseScreenMark = false
PlayerMapMarker.bUseQuickSign = false
PlayerMapMarker.bUseNavigator = false
PlayerMapMarker.bUseWidgetComponent = false
PlayerMapMarker.ESPBoneName = "head"
PlayerMapMarker.ESPWorldOffsetZ = 0
PlayerMapMarker.ESPAnchorOffsetX = 35
PlayerMapMarker.ESPAnchorOffsetY = 0
PlayerMapMarker.ESPTextOffsetX = 0
PlayerMapMarker.ESPTextOffsetY = 0
PlayerMapMarker.ESPWidgetAlignment = FVector2D_ESP9 and FVector2D_ESP9(0.5, 1.0) or {X=0.5, Y=1.0}
PlayerMapMarker.ESPWidgetSize = FVector2D_ESP9 and FVector2D_ESP9(70, 21) or {X=70, Y=21}
PlayerMapMarker.ESPWidgetAutoSize = true
PlayerMapMarker.ESPWidgetZOrder = 2
PlayerMapMarker.bShowDistance = true
PlayerMapMarker.DistanceUnit = "m"
PlayerMapMarker.WeaponIconBrushW = 96
PlayerMapMarker.WeaponIconBrushH = 48
PlayerMapMarker.HPWidgetSwitcherTypeIndex = 0
PlayerMapMarker.HPWidgetSwitcherType2Index = 0
PlayerMapMarker.bForceSwitcherIndexEveryUpdate = true
PlayerMapMarker.bUseSnapLines = false
PlayerMapMarker.SnapLineThickness = 1.4
PlayerMapMarker.SnapLineOriginY = 70  -- (Value badhane se counter aur niche aayega)
PlayerMapMarker.SnapLineOriginOffsetX = 0
PlayerMapMarker.SnapLineHeadOffsetX = 0
PlayerMapMarker.SnapLineHeadOffsetY = -14
PlayerMapMarker.SnapLineColor = FLinearColor_ESP9 and FLinearColor_ESP9(1.0, 0.85, 0.0, 1.0) or {R=255, G=217, B=0, A=255}
PlayerMapMarker.SnapLineOpacity = 0.9

PlayerMapMarker.SkeletonThickness = 0.8
PlayerMapMarker.SkeletonColor = nil
PlayerMapMarker.SkeletonOpacity = 0.8
PlayerMapMarker.SkeletonMaxDistance = 100000
PlayerMapMarker.bUseVisibilityColor = true
PlayerMapMarker.SkeletonVisibleColor = FLinearColor_ESP9 and FLinearColor_ESP9(1.0, 0.85, 0.0, 0.8) or {R=255,G=217,B=0,A=200}
PlayerMapMarker.SkeletonCoverColor = FLinearColor_ESP9 and FLinearColor_ESP9(0.9, 0.0, 0.0, 0.6) or {R=230,G=0,B=0,A=150}
PlayerMapMarker.SkeletonWidgets = {}
PlayerMapMarker._StaticBoneLocCache = {}
PlayerMapMarker.SkeletonChains = {
    {"neck_01", "lowerarm_r", "hand_r"},
    {"neck_01", "lowerarm_l", "hand_l"},
    {"head", "neck_01", "pelvis"},
    {"pelvis", "calf_r", "foot_r"},
    {"pelvis", "calf_l", "foot_l"}
}
PlayerMapMarker.BoneNameFallbacks = {
    ["head"] = {"head", "Head", "head_socket"},
    ["neck_01"] = {"neck_01", "Neck_01", "neck", "Neck"},
    ["clavicle_r"] = {"clavicle_r", "Clavicle_R", "clavicle_R"},
    ["upperarm_r"] = {"upperarm_r", "UpperArm_R", "arm_r", "arm_r_01"},
    ["lowerarm_r"] = {"lowerarm_r", "LowerArm_R", "forearm_r"},
    ["hand_r"] = {"hand_r", "Hand_R", "hand_r_socket"},
    ["clavicle_l"] = {"clavicle_l", "Clavicle_L", "clavicle_L"},
    ["upperarm_l"] = {"upperarm_l", "UpperArm_L", "arm_l", "arm_l_01"},
    ["lowerarm_l"] = {"lowerarm_l", "LowerArm_L", "forearm_l"},
    ["hand_l"] = {"hand_l", "Hand_L", "hand_l_socket"},
    ["spine_03"] = {"spine_03", "Spine_03", "spine_02", "spine"},
    ["spine_02"] = {"spine_02", "Spine_02", "spine_01"},
    ["pelvis"] = {"pelvis", "Pelvis", "hip"},
    ["thigh_r"] = {"thigh_r", "Thigh_R", "leg_r"},
    ["calf_r"] = {"calf_r", "Calf_R", "shin_r"},
    ["foot_r"] = {"foot_r", "Foot_R", "foot_r_socket"},
    ["thigh_l"] = {"thigh_l", "Thigh_L", "leg_l"},
    ["calf_l"] = {"calf_l", "Calf_L", "shin_l"},
    ["foot_l"] = {"foot_l", "Foot_L", "foot_l_socket"},
}

PlayerMapMarker.MapAddedFlag = 4
PlayerMapMarker.nUpdateInterval = 0.8
PlayerMapMarker.bUseFrameTick = false
PlayerMapMarker.nHeavyScanFrameInterval = 20
PlayerMapMarker.nDistanceUpdateFrameInterval = 6
PlayerMapMarker.bIncludeMe = false
PlayerMapMarker.bIncludeAI = true
PlayerMapMarker.bUseServerMarks = false
PlayerMapMarker.bActive = false
PlayerMapMarker.MarkMap = {}
PlayerMapMarker.PlayerInfo = {}
PlayerMapMarker.ESPCanvas = nil
PlayerMapMarker.ESPWidgets = {}
PlayerMapMarker.ESPWidgetPtrs = {}
PlayerMapMarker.SnapLineWidgets = {}
PlayerMapMarker._cachedViewportW = 1920
PlayerMapMarker._cachedViewportH = 1080
PlayerMapMarker._FrameCount = 0
PlayerMapMarker._bTickRegistered = false
PlayerMapMarker._CachedAllChars = nil
PlayerMapMarker._CachedMyLoc = nil
PlayerMapMarker._CachedMyKey = nil
PlayerMapMarker.WidgetComps = {}
PlayerMapMarker._bAllPathsFailed = false
PlayerMapMarker._bLightUpdateScheduled = false
PlayerMapMarker._LightUpdateInterval = 0.10
PlayerMapMarker._bDistanceUpdateScheduled = false
PlayerMapMarker._DistanceUpdateInterval = 0.2
PlayerMapMarker._bScreenMarkConfigSetup = false

local function IsValid_ESP9(obj)
    if obj == nil then return false end
    if slua and slua.isValid then return slua.isValid(obj) end
    return obj ~= nil
end

function PlayerMapMarker.GetGameplayData()
    if PlayerMapMarker._CachedGameplayData then return PlayerMapMarker._CachedGameplayData end
    local ok, GDP = pcall(function() return require("GameLua.GameCore.Data.GameplayData") end)
    if ok and GDP then PlayerMapMarker._CachedGameplayData = GDP return GDP end
    return nil
end

function PlayerMapMarker.GetMyPlayerController()
    local PC = PlayerMapMarker._CachedPC
    if PC and IsValid_ESP9(PC) then return PC end
    local GDP = PlayerMapMarker.GetGameplayData()
    if not GDP then return nil end
    pcall(function() PC = GDP.GetPlayerController and GDP.GetPlayerController() end)
    if PC and IsValid_ESP9(PC) then PlayerMapMarker._CachedPC = PC return PC end
    return nil
end

function PlayerMapMarker.GetCGameState()
    if CGameState and IsValid_ESP9(CGameState) then return CGameState end
    if PlayerMapMarker._CachedCGameState and IsValid_ESP9(PlayerMapMarker._CachedCGameState) then return PlayerMapMarker._CachedCGameState end
    local ok, GS = pcall(function() return require("GameLua.GameCore.Data.CGameState") end)
    if ok and GS then PlayerMapMarker._CachedCGameState = GS return GS end
    return nil
end

function PlayerMapMarker.GetAllCharacters()
    local AllChars = {}
    pcall(function()
        local Pawns = Game:GetAllPlayerPawns()
        if Pawns then
            for _, Pawn in pairs(Pawns) do
                if Pawn and slua.isValid(Pawn) then
                    local pKey = nil
                    if Pawn.GetPlayerKey then pKey = Pawn:GetPlayerKey() end
                    if not pKey and Pawn.PlayerKey then pKey = Pawn.PlayerKey end
                    if not pKey and Pawn.PlayerState and Pawn.PlayerState.PlayerKey then pKey = Pawn.PlayerState.PlayerKey end
                    if pKey then AllChars[pKey] = Pawn end
                end
            end
        end
    end)
    if not next(AllChars) then
        local GS = PlayerMapMarker.GetCGameState()
        if GS and GS.GetAllCharacters then pcall(function() AllChars = GS:GetAllCharacters() end) end
    end
    return AllChars
end

function PlayerMapMarker.GetMyPlayerKey()
    local PC = PlayerMapMarker.GetMyPlayerController()
    if not IsValid_ESP9(PC) then return nil end
    local MyKey = nil
    pcall(function()
        if PC.GetPlayerKey then MyKey = PC:GetPlayerKey()
        elseif PC.PlayerState and PC.PlayerState.PlayerKey then MyKey = PC.PlayerState.PlayerKey end
    end)
    return MyKey
end

function PlayerMapMarker.IsMe(Character, PlayerKey, MyKey)
    local bIsMe = false
    pcall(function()
        local GDP = PlayerMapMarker.GetGameplayData()
        if GDP and GDP.GetLocalCharacter then
            local MyChar = GDP.GetLocalCharacter()
            if MyChar and Character == MyChar then bIsMe = true return end
        end
        local PC = PlayerMapMarker.GetMyPlayerController()
        if PC and PC.GetPawn then
            local Pawn = PC:GetPawn()
            if Pawn and Character == Pawn then bIsMe = true return end
        end
    end)
    if not bIsMe and MyKey ~= nil and PlayerKey ~= nil then bIsMe = (tostring(PlayerKey) == tostring(MyKey)) end
    return bIsMe
end

function PlayerMapMarker.GetCharacterLocation(Character)
    if not IsValid_ESP9(Character) then return nil end
    local Loc = nil
    pcall(function() if Character.K2_GetActorLocation then Loc = Character:K2_GetActorLocation() end end)
    if not Loc then pcall(function() if Game and Game.GetActorLocation then Loc = Game:GetActorLocation(Character) end end) end
    return Loc
end

function PlayerMapMarker.CalcDistance(Loc1, Loc2)
    if not Loc1 or not Loc2 then return nil end
    local Dist = nil
    pcall(function() if FVector_ESP9 and FVector_ESP9.Dist2D then Dist = FVector_ESP9.Dist2D(Loc1, Loc2) end end)
    if not Dist then
        pcall(function()
            local DX = (Loc1.X or 0) - (Loc2.X or 0)
            local DY = (Loc1.Y or 0) - (Loc2.Y or 0)
            Dist = math.sqrt(DX * DX + DY * DY)
        end)
    end
    return Dist
end

function PlayerMapMarker.GetDistanceString(MyLoc, TargetLoc)
    if not PlayerMapMarker.bShowDistance then return "" end
    if not MyLoc or not TargetLoc then return "" end
    local Dist = PlayerMapMarker.CalcDistance(MyLoc, TargetLoc)
    if not Dist then return "" end
    local Meters = Dist / 100
    if Meters < 1000 then return string.format("%dm", math.floor(Meters))
    else return string.format("%.1fkm", Meters / 1000) end
end

function PlayerMapMarker.GetMyLocation()
    local GDP = PlayerMapMarker.GetGameplayData()
    if not GDP then return nil end
    local MyChar = nil
    pcall(function() MyChar = GDP.GetLocalCharacter and GDP.GetLocalCharacter() end)
    if not IsValid_ESP9(MyChar) then return nil end
    return PlayerMapMarker.GetCharacterLocation(MyChar)
end

function PlayerMapMarker.GetPlayerName(Character)
    if not IsValid_ESP9(Character) then return "Unknown" end
    local Name = nil
    pcall(function() if Character.GetPlayerNameSafety then Name = Character:GetPlayerNameSafety() end end)
    if not Name then
        pcall(function()
            local PS = nil
            if Character.GetPlayerStateSafety then PS = Character:GetPlayerStateSafety()
            elseif Character.GetPlayerState then PS = Character:GetPlayerState() end
            if IsValid_ESP9(PS) and PS.GetPlayerName then Name = PS:GetPlayerName() end
        end)
    end
    return Name or "Unknown"
end

function PlayerMapMarker.IsAI(Character)
    local bAI = false
    pcall(function() if Game and Game.IsAI then bAI = Game:IsAI(Character) end end)
    return bAI
end

function PlayerMapMarker.IsAlive(Character)
    local bAlive = true
    pcall(function() if Character.IsAlive then bAlive = Character:IsAlive() end end)
    return bAlive
end

function PlayerMapMarker.GetTeamID(Character)
    if not IsValid_ESP9(Character) then return nil end
    local TeamID = nil
    pcall(function() if Character.GetTeamID then TeamID = Character:GetTeamID() end end)
    if not TeamID then
        pcall(function()
            local PS = nil
            if Character.GetPlayerStateSafety then PS = Character:GetPlayerStateSafety()
            elseif Character.GetPlayerState then PS = Character:GetPlayerState() end
            if IsValid_ESP9(PS) and PS.GetTeamID then TeamID = PS:GetTeamID()
            elseif IsValid_ESP9(PS) and PS.TeamID then TeamID = PS.TeamID end
        end)
    end
    if not TeamID then pcall(function() if Character.TeamID then TeamID = Character.TeamID end end) end
    return TeamID
end

function PlayerMapMarker.GetTeamColor(TeamID)
    if TeamID == nil or TeamID == 0 then
        return FLinearColor_ESP9 and FLinearColor_ESP9(0.2, 0.4, 1.0, 1.0) or {R=50,G=100,B=255,A=255}
    end
    local TeamColors = {
        [1]={R=255,G=50,B=50,A=255,fR=1.0,fG=0.2,fB=0.2},
        [2]={R=50,G=255,B=50,A=255,fR=0.2,fG=1.0,fB=0.2},
        [3]={R=50,G=100,B=255,A=255,fR=0.2,fG=0.4,fB=1.0},
        [4]={R=255,G=255,B=50,A=255,fR=1.0,fG=1.0,fB=0.2},
        [5]={R=255,G=50,B=255,A=255,fR=1.0,fG=0.2,fB=1.0},
        [6]={R=50,G=255,B=255,A=255,fR=0.2,fG=1.0,fB=1.0},
        [7]={R=255,G=150,B=50,A=255,fR=1.0,fG=0.6,fB=0.2},
        [8]={R=150,G=50,B=255,A=255,fR=0.6,fG=0.2,fB=1.0},
        [9]={R=200,G=255,B=50,A=255,fR=0.8,fG=1.0,fB=0.2},
        [10]={R=50,G=150,B=255,A=255,fR=0.2,fG=0.6,fB=1.0},
        [11]={R=255,G=100,B=150,A=255,fR=1.0,fG=0.4,fB=0.6},
        [12]={R=100,G=255,B=150,A=255,fR=0.4,fG=1.0,fB=0.6},
        [13]={R=150,G=150,B=50,A=255,fR=0.6,fG=0.6,fB=0.2},
        [14]={R=50,G=200,B=150,A=255,fR=0.2,fG=0.8,fB=0.6},
        [15]={R=255,G=200,B=50,A=255,fR=1.0,fG=0.8,fB=0.2}
    }
    local colorIndex = (TeamID % 15)
    if colorIndex == 0 then colorIndex = 15 end
    local c = TeamColors[colorIndex]
    return FLinearColor_ESP9 and FLinearColor_ESP9(c.fR, c.fG, c.fB, 1.0) or {R=c.R, G=c.G, B=c.B, A=c.A}
end

function PlayerMapMarker.InitESPCanvas()
    if PlayerMapMarker.ESPCanvas and Game:IsValid(PlayerMapMarker.ESPCanvas) then return true end
    local InGameUITools = nil
    pcall(function() InGameUITools = require("GameLua.Mod.BaseMod.Common.UI.InGameUITools") end)
    if not InGameUITools then return false end
    local MainControlBaseUI = nil
    pcall(function() MainControlBaseUI = InGameUITools.GetMainControlBaseUI() end)
    if not MainControlBaseUI or not Game:IsValid(MainControlBaseUI) then return false end
    local ParentCanvas = nil
    pcall(function()
        if MainControlBaseUI.CanvasPanel_0 and Game:IsValid(MainControlBaseUI.CanvasPanel_0) then ParentCanvas = MainControlBaseUI.CanvasPanel_0
        elseif MainControlBaseUI.CanvasPanel_42 and Game:IsValid(MainControlBaseUI.CanvasPanel_42) then ParentCanvas = MainControlBaseUI.CanvasPanel_42 end
    end)
    if not ParentCanvas then return false end
    PlayerMapMarker.ESPCanvas = ParentCanvas
    return true
end

function PlayerMapMarker.GetESPLocation(Character)
    if not IsValid_ESP9(Character) then return nil end
    local BoneLoc = PlayerMapMarker.GetCharacterLocation(Character)
    if BoneLoc then
        local heightOffset = 85
        pcall(function()
            if Character.bIsCrouched then heightOffset = 60 end
            if Character.IsProne and Character:IsProne() then heightOffset = 30 end
        end)
        pcall(function() BoneLoc.Z = BoneLoc.Z + heightOffset + (PlayerMapMarker.ESPWorldOffsetZ or 0) end)
    end
    return BoneLoc
end

function PlayerMapMarker.GetCharacterWeaponInfo(Character)
    if not IsValid_ESP9(Character) then return nil end
    local WeaponID, WeaponName, WeaponIconPath, WeaponIconTexture, CurrentWeapon = nil, nil, nil, nil, nil
    pcall(function() if Character.GetCurrentWeapon then CurrentWeapon = Character:GetCurrentWeapon() end end)
    if not CurrentWeapon then pcall(function() CurrentWeapon = Character.CurrentWeapon end) end
    if not CurrentWeapon then pcall(function() if Character.GetWeaponManager then local WM = Character:GetWeaponManager() if WM and WM.GetCurrentWeapon then CurrentWeapon = WM:GetCurrentWeapon() end end end) end
    if CurrentWeapon and IsValid_ESP9(CurrentWeapon) then
        pcall(function() if CurrentWeapon.GetWeaponID then WeaponID = CurrentWeapon:GetWeaponID() end end)
        if not WeaponID then pcall(function() WeaponID = CurrentWeapon.WeaponID end) end
        if not WeaponID then pcall(function() if CurrentWeapon.GetItemID then WeaponID = CurrentWeapon:GetItemID() end end) end
        pcall(function() if CurrentWeapon.GetWeaponName then WeaponName = CurrentWeapon:GetWeaponName() end end)
        pcall(function() if CurrentWeapon.GetWeaponIconPath then WeaponIconPath = CurrentWeapon:GetWeaponIconPath() end end)
        pcall(function() if CurrentWeapon.GetWeaponIcon then WeaponIconTexture = CurrentWeapon:GetWeaponIcon() end end)
    end
    if not WeaponID then
        pcall(function()
            local PS = nil
            if Character.GetPlayerStateSafety then PS = Character:GetPlayerStateSafety() elseif Character.GetPlayerState then PS = Character:GetPlayerState() end
            if PS and IsValid_ESP9(PS) then
                if PS.GetCurrentWeaponID then WeaponID = PS:GetCurrentWeaponID() end
                if not WeaponID and PS.CurWeaponID then WeaponID = PS.CurWeaponID end
            end
        end)
    end
    return { WeaponID = WeaponID, WeaponName = WeaponName, WeaponIconPath = WeaponIconPath, WeaponIconTexture = WeaponIconTexture, CurrentWeapon = CurrentWeapon }
end

PlayerMapMarker._OBHeadWidgetClass = nil
PlayerMapMarker._OBHeadWidgetLoadFailed = false

function PlayerMapMarker.CreateESPWidget()
    if not PlayerMapMarker.ESPCanvas or not Game:IsValid(PlayerMapMarker.ESPCanvas) then return nil end
    if PlayerMapMarker._OBHeadWidgetLoadFailed then return nil end

    if not PlayerMapMarker._OBHeadWidgetClass then
        pcall(function()
            local Path = "/Game/BluePrints/UI/OBUI/Item/OB_PlayerHeadHPItem_UIBP.OB_PlayerHeadHPItem_UIBP"
            local uClass = slua.loadClass(Path)
            if uClass then PlayerMapMarker._OBHeadWidgetClass = uClass end
        end)
        if not PlayerMapMarker._OBHeadWidgetClass then
            PlayerMapMarker._OBHeadWidgetLoadFailed = true
            return nil
        end
    end

    local Widget = nil
    pcall(function()
        local STExtraBlueprintFunctionLibrary = import("STExtraBlueprintFunctionLibrary")
        local PC = PlayerMapMarker.GetMyPlayerController()
        local OuterObj = IsValid_ESP9(PC) and PC.Object or PlayerMapMarker.ESPCanvas
        Widget = STExtraBlueprintFunctionLibrary.CreateWidgetByClass(PlayerMapMarker._OBHeadWidgetClass, OuterObj)
    end)
    if not Widget then return nil end

    pcall(function() Widget:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end)
    pcall(function() Widget:SetRenderOpacity(1.0) end)

    -- Premium styling: apply yellow & red theme to the ESP widget
    local FSlateColor = import("SlateColor") or import("/Script/SlateCore.SlateColor")
    local premiumYellow = FLinearColor_ESP9 and FLinearColor_ESP9(1.0, 0.85, 0.0, 1.0) or {R=1,G=0.85,B=0,A=1}
    local premiumRedGlow = FLinearColor_ESP9 and FLinearColor_ESP9(1.0, 1.0, 1.0, 0.6) or {R=1,G=1,B=1,A=0.6}

    -- Try to style the widget background and border with premium red glow
    pcall(function()
        if Widget.SetBrushColor then Widget:SetBrushColor(FLinearColor_ESP9 and FLinearColor_ESP9(0.05, 0.02, 0.0, 0.85) or {R=0.05,G=0.02,B=0,A=0.85}) end
        if Widget.SetBrushColor then Widget:SetBrushColor(premiumRedGlow) end
    end)

    -- Try to apply render opacity and render scale for a premium look
    pcall(function() Widget:SetRenderOpacity(1.0) end)

    local NameText = nil
    local HealthFill = nil
    pcall(function()
        NameText = Widget.TextBlock_TeamName
        if NameText and slua.isValid(NameText) then pcall(function() NameText:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end) end
        if Widget.TextBlock_PlayerName and slua.isValid(Widget.TextBlock_PlayerName) then pcall(function() Widget.TextBlock_PlayerName:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end) end
        local SizeBox_HP = Widget.SizeBox_HP
        if SizeBox_HP and slua.isValid(SizeBox_HP) then
            pcall(function() SizeBox_HP:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end)
            local ExistingChild = nil
            pcall(function() if SizeBox_HP.GetContent then ExistingChild = SizeBox_HP:GetContent() end end)
            if ExistingChild and slua.isValid(ExistingChild) then
                local FoundPB = PlayerMapMarker.FindProgressBarInWidget(ExistingChild, 0, 5)
                if FoundPB and slua.isValid(FoundPB) then HealthFill = FoundPB end
            end
        end
    end)

    local WidgetData = {
        Container = Widget,
        NameText = NameText,
        HealthFill = HealthFill,
        IsGameWidget = true,
        HasChildren = (NameText ~= nil)
    }
    return WidgetData
end

function PlayerMapMarker.FindProgressBarInWidget(WidgetObj, Depth, MaxDepth)
    if not WidgetObj or not slua.isValid(WidgetObj) then return nil end
    Depth = Depth or 0
    MaxDepth = MaxDepth or 5
    if Depth > MaxDepth then return nil end

    local bIsPB = false
    pcall(function() if WidgetObj.SetPercent and WidgetObj.SetFillColorAndOpacity then bIsPB = true end end)
    if bIsPB then return WidgetObj end

    local nChildren = 0
    pcall(function() if WidgetObj.GetChildrenCount then nChildren = WidgetObj:GetChildrenCount() end end)
    for i = 0, math.max(nChildren - 1, 0) do
        local child = nil
        pcall(function() child = WidgetObj:GetChildAt(i) end)
        if child and slua.isValid(child) then
            local result = PlayerMapMarker.FindProgressBarInWidget(child, Depth + 1, MaxDepth)
            if result then return result end
        end
    end
    return nil
end

function PlayerMapMarker.ApplyTeamColor(Widget, TeamID)
    if not Widget or not Widget.Container then return end
    if not _G.Mod_ESP_ShowTeamColor then return end
    local color = PlayerMapMarker.GetTeamColor(TeamID)
    if not color then return end
    pcall(function()
        local W = Widget.Container
        if not W or not slua.isValid(W) then return end
        if W.SetTeamColor then pcall(function() W:SetTeamColor(TeamID) end) end
    end)
end

function PlayerMapMarker.UpdateESPText(Widget, Text)
    if not Widget then return end
    if Widget._LastESPText == Text then return end
    Widget._LastESPText = Text

    -- Premium yellow text color for ESP names
    local FSlateColor = import("SlateColor") or import("/Script/SlateCore.SlateColor")
    local premiumYellow = FLinearColor_ESP9 and FLinearColor_ESP9(1.0, 0.0, 0.0, 1.0) or {R=255,G=0,B=0,A=255}

    local function applyText(w, txt)
        if not w or not slua.isValid(w) then return end
        if txt == "" then
            pcall(function() w:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed) end)
            return
        else
            pcall(function() w:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end)
        end
        pcall(function() w:SetText(txt) end)
        -- Apply premium yellow text color
        pcall(function()
            if FSlateColor then w:SetColorAndOpacity(FSlateColor(premiumYellow))
            else w:SetColorAndOpacity(premiumYellow) end
        end)
    end

    if Widget.NameText and slua.isValid(Widget.NameText) then applyText(Widget.NameText, Text) end
    if Widget.IsGameWidget and Widget.Container then
        pcall(function()
            local W = Widget.Container
            if W and slua.isValid(W) then
                applyText(W.TextBlock_TeamName, Text)
                applyText(W.TextBlock_PlayerName, Text)
            end
        end)
    end
end

function PlayerMapMarker.UpdateESPHealth(Widget, pct)
    if not Widget then return end
    Widget.LastPct = pct
    local bShowHP = _G.Mod_ESP_ShowHealthBar
    if not bShowHP then return end

    if PlayerMapMarker.bForceSwitcherIndexEveryUpdate and Widget.Container then
        pcall(function()
            local W = Widget.Container
            if W and slua.isValid(W) then
                if W.WidgetSwitcher_Type and slua.isValid(W.WidgetSwitcher_Type) then pcall(function() if W.WidgetSwitcher_Type.SetActiveWidgetIndex then W.WidgetSwitcher_Type:SetActiveWidgetIndex(PlayerMapMarker.HPWidgetSwitcherTypeIndex) end end) end
                if W.WidgetSwitcher_Type2 and slua.isValid(W.WidgetSwitcher_Type2) then pcall(function() if W.WidgetSwitcher_Type2.SetActiveWidgetIndex then W.WidgetSwitcher_Type2:SetActiveWidgetIndex(PlayerMapMarker.HPWidgetSwitcherType2Index) end end) end
            end
        end)
    end

    if Widget.HealthFill then
        local bValid = false
        pcall(function() bValid = slua.isValid(Widget.HealthFill) end)
        if bValid then
            pcall(function()
                if Widget.HealthFill.SetPercent then
                    Widget.HealthFill:SetPercent(pct)
                    local color
                    color = FLinearColor_ESP9 and FLinearColor_ESP9(0.0, 1.0, 0.0, 1.0) or {R=0,G=255,B=0,A=255}
if Widget.HealthFill.SetFillColorAndOpacity then Widget.HealthFill:SetFillColorAndOpacity(color) end

                    if Widget.HealthFill.SetFillColorAndOpacity then Widget.HealthFill:SetFillColorAndOpacity(color) end
                end
            end)
        end
    end
end

function PlayerMapMarker.UpdateESPPositionWithPC(Widget, WorldLoc, PC, CanvasPos)
    if not Widget or not IsValid_ESP9(PC) then return false end

    local Container = Widget.Container or Widget
    local bOnScreen = true

    if not CanvasPos then
        if not WorldLoc then return false end
        bOnScreen, CanvasPos = PlayerMapMarker.ProjectWorldToCanvasLocal(PC, WorldLoc)
    end

    if not bOnScreen then pcall(function() Container:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed) end) return false end

    pcall(function()
        local bShowAnyUI = _G.Mod_ESP_ShowName or _G.Mod_ESP_ShowDistance or _G.Mod_ESP_ShowHealthBar or _G.Mod_ESP_ShowTeamColor or _G.Mod_ESP_ShowWeaponIcon
        if bShowAnyUI then Container:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible)
        else Container:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed) end

        if PlayerMapMarker.ESPCanvas and Game:IsValid(PlayerMapMarker.ESPCanvas) then
            local ptr = tostring(Container)
            local Slot = PlayerMapMarker.ESPWidgetPtrs[ptr]
            if not Slot or not slua.isValid(Slot) then
                local addedSlot = PlayerMapMarker.ESPCanvas:AddChildToCanvas(Container)
                if addedSlot and slua.isValid(addedSlot) then
                    Slot = addedSlot
                    PlayerMapMarker.ESPWidgetPtrs[ptr] = addedSlot
                    pcall(function() Slot:SetAutoSize(true) end)
                    pcall(function() Slot:SetAlignment(FVector2D_ESP9 and FVector2D_ESP9(0.5, 1.0) or {X=0.5, Y=1.0}) end)
                    pcall(function() Slot:SetZOrder(PlayerMapMarker.ESPWidgetZOrder or 20) end)
                end
            end
            if Slot and slua.isValid(Slot) then
                local finalX = CanvasPos.X + (PlayerMapMarker.ESPAnchorOffsetX or 0)
                local finalY = CanvasPos.Y + (PlayerMapMarker.ESPAnchorOffsetY or 0)
                if not Widget._CachedPosVec then Widget._CachedPosVec = FVector2D_ESP9 and FVector2D_ESP9(finalX, finalY) or {X=finalX, Y=finalY}
                else Widget._CachedPosVec.X = finalX; Widget._CachedPosVec.Y = finalY end
                pcall(function() Slot:SetPosition(Widget._CachedPosVec) end)
            end
        end
    end)
    return true
end

PlayerMapMarker._CanvasScaleX = 1.0
PlayerMapMarker._CanvasScaleY = 1.0
PlayerMapMarker._CanvasOffsetX = 0.0
PlayerMapMarker._CanvasOffsetY = 0.0

function PlayerMapMarker.UpdateCanvasTransform(PC)
    if not PlayerMapMarker.ESPCanvas or not Game:IsValid(PlayerMapMarker.ESPCanvas) then return end

    local success = false
    pcall(function()
        local SBL = SlateBlueprintLibrary
        if SBL and SBL.AbsoluteToLocal then
            local cg = PlayerMapMarker.ESPCanvas:GetCachedGeometry()
            if cg then
                local pt0 = SBL.AbsoluteToLocal(cg, FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0, Y=0})
                local pt1 = SBL.AbsoluteToLocal(cg, FVector2D_ESP9 and FVector2D_ESP9(100, 100) or {X=100, Y=100})
                if pt0 and pt1 then
                    PlayerMapMarker._CanvasScaleX = (pt1.X - pt0.X) / 100
                    PlayerMapMarker._CanvasScaleY = (pt1.Y - pt0.Y) / 100
                    PlayerMapMarker._CanvasOffsetX = pt0.X
                    PlayerMapMarker._CanvasOffsetY = pt0.Y
                    success = true
                end
            end
        end
    end)

    if not success then
        local scale = 1.0
        if WidgetLayoutLibrary and WidgetLayoutLibrary.GetViewportScale then scale = WidgetLayoutLibrary.GetViewportScale(PC) or 1.0 end
        PlayerMapMarker._CanvasScaleX = 1.0 / scale
        PlayerMapMarker._CanvasScaleY = 1.0 / scale
        PlayerMapMarker._CanvasOffsetX = 0
        PlayerMapMarker._CanvasOffsetY = 0
    end
end

function PlayerMapMarker.ScreenPixelToCanvasLocal(PC, ScreenPixelPos)
    if not ScreenPixelPos then return FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0, Y=0} end
    local scaleX = PlayerMapMarker._CanvasScaleX or 1.0
    local scaleY = PlayerMapMarker._CanvasScaleY or 1.0
    local offsetX = PlayerMapMarker._CanvasOffsetX or 0
    local offsetY = PlayerMapMarker._CanvasOffsetY or 0
    return (FVector2D_ESP9 and FVector2D_ESP9(ScreenPixelPos.X * scaleX + offsetX, ScreenPixelPos.Y * scaleY + offsetY)) or {X = ScreenPixelPos.X * scaleX + offsetX, Y = ScreenPixelPos.Y * scaleY + offsetY}
end

function PlayerMapMarker.ProjectWorldToCanvasLocal(PC, WorldLoc)
    if not IsValid_ESP9(PC) or not WorldLoc then return false, (FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0, Y=0}) end

    local ScreenPixelPos = FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0, Y=0}
    local bOK = false
    pcall(function()
        local res = PC:ProjectWorldLocationToScreen(WorldLoc, ScreenPixelPos, true)
        if res == true or res == 1 or (ScreenPixelPos and (ScreenPixelPos.X ~= 0 or ScreenPixelPos.Y ~= 0)) then bOK = true end
    end)

    if not bOK or not ScreenPixelPos or (ScreenPixelPos.X == 0 and ScreenPixelPos.Y == 0) then return false, (FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0, Y=0}) end

    local CanvasLocalPos = PlayerMapMarker.ScreenPixelToCanvasLocal(PC, ScreenPixelPos)
    return true, CanvasLocalPos
end

function PlayerMapMarker.GetSnapLineStartPos(PC)
    local screenPixelW, screenPixelH = 0, 0
    local scale = 1.0

    pcall(function()
        if PC and PC.GetViewportSize then
            local vs = FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0,Y=0}
            PC:GetViewportSize(vs)
            if vs and vs.X and vs.X > 200 then screenPixelW = vs.X screenPixelH = vs.Y end
        end
    end)

    if screenPixelW <= 200 then
        pcall(function()
            local WLL = WidgetLayoutLibrary
            if WLL and WLL.GetViewportSize then
                local vs = WLL.GetViewportSize(PC)
                if vs and vs.X and vs.X > 200 then screenPixelW = vs.X screenPixelH = vs.Y end
            end
        end)
    end

    pcall(function()
        local WLL = WidgetLayoutLibrary
        if WLL and WLL.GetViewportScale then
            local s = WLL.GetViewportScale(PC)
            if s and type(s) == "number" and s > 0 then scale = s end
        end
    end)

    if screenPixelW <= 200 then
        screenPixelW = (PlayerMapMarker._cachedViewportW or 1920) * scale
        screenPixelH = (PlayerMapMarker._cachedViewportH or 1080) * scale
    end

    if not PlayerMapMarker._CachedTopCenterPixel then PlayerMapMarker._CachedTopCenterPixel = FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0,Y=0} end
    PlayerMapMarker._CachedTopCenterPixel.X = screenPixelW / 2.0
    PlayerMapMarker._CachedTopCenterPixel.Y = (PlayerMapMarker.SnapLineOriginY or 50) * scale

    local fromCanvasPos = PlayerMapMarker.ScreenPixelToCanvasLocal(PC, PlayerMapMarker._CachedTopCenterPixel)
    return fromCanvasPos.X + (PlayerMapMarker.SnapLineOriginOffsetX or 0), fromCanvasPos.Y
end

function PlayerMapMarker.GetSnapLineStartPos(PC)
    local screenPixelW, screenPixelH = 0, 0
    local scale = 1.0

    pcall(function()
        if PC and PC.GetViewportSize then
            local vs = FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0,Y=0}
            PC:GetViewportSize(vs)
            if vs and vs.X and vs.X > 200 then screenPixelW = vs.X screenPixelH = vs.Y end
        end
    end)

    if screenPixelW <= 200 then
        pcall(function()
            local WLL = WidgetLayoutLibrary
            if WLL and WLL.GetViewportSize then
                local vs = WLL.GetViewportSize(PC)
                if vs and vs.X and vs.X > 200 then screenPixelW = vs.X screenPixelH = vs.Y end
            end
        end)
    end

    pcall(function()
        local WLL = WidgetLayoutLibrary
        if WLL and WLL.GetViewportScale then
            local s = WLL.GetViewportScale(PC)
            if s and type(s) == "number" and s > 0 then scale = s end
        end
    end)

    if screenPixelW <= 200 then
        screenPixelW = (PlayerMapMarker._cachedViewportW or 1920) * scale
        screenPixelH = (PlayerMapMarker._cachedViewportH or 1080) * scale
    end

    if not PlayerMapMarker._CachedTopCenterPixel then PlayerMapMarker._CachedTopCenterPixel = FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0,Y=0} end
    PlayerMapMarker._CachedTopCenterPixel.X = screenPixelW / 2.0
    PlayerMapMarker._CachedTopCenterPixel.Y = (PlayerMapMarker.SnapLineOriginY or 50) * scale

    local fromCanvasPos = PlayerMapMarker.ScreenPixelToCanvasLocal(PC, PlayerMapMarker._CachedTopCenterPixel)
    return fromCanvasPos.X + (PlayerMapMarker.SnapLineOriginOffsetX or 0), fromCanvasPos.Y
end

-- ============================================================
-- SNAPLINE CREATE — With Color Sync from Chams Visible Color
-- ============================================================
function PlayerMapMarker.CreateSnapLine()
    if not PlayerMapMarker.ESPCanvas or not Game:IsValid(PlayerMapMarker.ESPCanvas) then return nil end

    -- Premium 2-layer snapline: glow + core
    local layerDefs = {
        -- Layer 1: Glow (wider, behind)
        {r = 0.9, g = 0.05, b = 0.0, a = 0.35, thick = 2.5, z = 0},
        -- Layer 2: Bright core (sharp, front)
        {r = 1.0, g = 0.85, b = 0.0, a = 0.9, thick = 1.0, z = 1},
    }

    -- ===== Snapline color sync with Chams visible color =====
    if _G.SnapLineCustomColor then
        layerDefs[1].r = _G.SnapLineCustomColor.R
        layerDefs[1].g = _G.SnapLineCustomColor.G
        layerDefs[1].b = _G.SnapLineCustomColor.B
        layerDefs[1].a = 0.4
        layerDefs[2].r = _G.SnapLineCustomColor.R
        layerDefs[2].g = _G.SnapLineCustomColor.G
        layerDefs[2].b = _G.SnapLineCustomColor.B
        layerDefs[2].a = 1.0
    end

    local Layers = {}
    for _, ld in ipairs(layerDefs) do
        local Border = nil
        pcall(function() Border = CGame:NewObjectFromPath("/Script/UMG.Border", PlayerMapMarker.ESPCanvas) end)
        if Border and slua.isValid(Border) then
            local lc = FLinearColor_ESP9 and FLinearColor_ESP9(ld.r, ld.g, ld.b, ld.a) or {R=ld.r,G=ld.g,B=ld.b,A=ld.a}
            pcall(function() Border:SetBrushColor(lc) end)
            pcall(function() Border:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end)
            pcall(function() Border.RenderTransformPivot = FVector2D_ESP9 and FVector2D_ESP9(0.0, 0.5) or {X=0,Y=0.5} end)
            pcall(function() Border:SetRenderTransformPivot(FVector2D_ESP9 and FVector2D_ESP9(0.0, 0.5) or {X=0,Y=0.5}) end)

            local Slot = nil
            pcall(function()
                Slot = PlayerMapMarker.ESPCanvas:AddChildToCanvas(Border)
                if Slot then Slot:SetAutoSize(false) Slot:SetZOrder(ld.z) end
            end)
            if Slot then
                table.insert(Layers, { Widget = Border, Slot = Slot, Thick = ld.thick })
            end
        end
    end

    if #Layers == 0 then return nil end

    -- Return composite structure; .Widget and .Slot point to the core (front) layer for compatibility
    local coreLayer = Layers[2] or Layers[1]
    return {
        Widget = coreLayer.Widget,
        Slot = coreLayer.Slot,
        Layers = Layers,
        _CachedPosVec = nil,
        _CachedSizeVec = nil,
    }
end

function PlayerMapMarker.UpdateSnapLine(KeyStr, CanvasPos, bOnScreen, fromX, fromY)
    if not PlayerMapMarker.bUseSnapLines then return end
    if not PlayerMapMarker.ESPCanvas or not Game:IsValid(PlayerMapMarker.ESPCanvas) then return end

    local LineData = PlayerMapMarker.SnapLineWidgets[KeyStr]
    -- Validate: if multi-layer, check all layers; if single, check the one
    local function IsLineDataValid(ld)
        if not ld or not ld.Widget or not slua.isValid(ld.Widget) or not ld.Slot then return false end
        if ld.Layers then
            for _, layer in ipairs(ld.Layers) do
                if not layer.Widget or not slua.isValid(layer.Widget) or not layer.Slot then return false end
            end
        end
        return true
    end

    if LineData and not IsLineDataValid(LineData) then
        PlayerMapMarker.RemoveSnapLine(KeyStr)
        LineData = nil
    end

    if not bOnScreen or not CanvasPos then
        if LineData then
            if LineData.Layers then
                for _, layer in ipairs(LineData.Layers) do
                    if layer.Widget and slua.isValid(layer.Widget) then
                        pcall(function() layer.Widget:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed) end)
                    end
                end
            elseif LineData.Widget and slua.isValid(LineData.Widget) then
                pcall(function() LineData.Widget:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed) end)
            end
        end
        return
    end

    if not LineData then
        LineData = PlayerMapMarker.CreateSnapLine()
        if not LineData or not LineData.Widget or not LineData.Slot then return end
        PlayerMapMarker.SnapLineWidgets[KeyStr] = LineData
    end

    local toX = CanvasPos.X + (PlayerMapMarker.SnapLineHeadOffsetX or 0)
    local toY = CanvasPos.Y + (PlayerMapMarker.SnapLineHeadOffsetY or 0)

    local dx = toX - fromX
    local dy = toY - fromY
    local length = math.sqrt(dx * dx + dy * dy)
    local baseThick = PlayerMapMarker.SnapLineThickness or 3.0
    local angle_rad = 0
    if math.atan2 then angle_rad = math.atan2(dy, dx) else angle_rad = math.atan(dy, dx) end
    local angle = angle_rad * (180.0 / math.pi)

    local FLinearColor_ESP9 = _G.FLinearColor or import("LinearColor")

    -- Update all layers with their respective thickness multipliers and INSTANT COLOR
    if LineData.Layers then
        for i, layer in ipairs(LineData.Layers) do
            local lt = baseThick * (layer.Thick or 1.0)
            local lY = fromY - lt / 2.0
            pcall(function() layer.Widget:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end)

            -- ========================================================
            -- INSTANT COLOR SYNC: Color change hote hi instantly apply
            -- ========================================================
            if _G.SnapLineCustomColor then
                local alpha = (i == 1) and 0.35 or 0.9 -- Layer 1 is Glow, Layer 2 is Core
                local lc = FLinearColor_ESP9 and FLinearColor_ESP9(_G.SnapLineCustomColor.R, _G.SnapLineCustomColor.G, _G.SnapLineCustomColor.B, alpha) or {R=_G.SnapLineCustomColor.R, G=_G.SnapLineCustomColor.G, B=_G.SnapLineCustomColor.B, A=alpha}
                pcall(function() layer.Widget:SetBrushColor(lc) end)
            end
            -- ========================================================

            if not layer._posVec then
                layer._posVec = FVector2D_ESP9 and FVector2D_ESP9(fromX, lY) or {X=fromX, Y=lY}
                layer._sizeVec = FVector2D_ESP9 and FVector2D_ESP9(length, lt) or {X=length, Y=lt}
            else
                layer._posVec.X = fromX; layer._posVec.Y = lY
                layer._sizeVec.X = length; layer._sizeVec.Y = lt
            end
            pcall(function()
                layer.Slot:SetPosition(layer._posVec)
                layer.Slot:SetSize(layer._sizeVec)
            end)
            pcall(function() layer.Widget:SetRenderAngle(angle) end)
        end
    else
        -- Fallback: single-layer (legacy path)
        local Widget = LineData.Widget
        local Slot = LineData.Slot
        pcall(function() Widget:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end)

        -- ========================================================
        -- INSTANT COLOR SYNC (For Single Layer)
        -- ========================================================
        if _G.SnapLineCustomColor then
            pcall(function() Widget:SetBrushColor(_G.SnapLineCustomColor) end)
        end
        -- ========================================================

        if not LineData._CachedPosVec then
            LineData._CachedPosVec = FVector2D_ESP9 and FVector2D_ESP9(fromX, fromY - baseThick / 2.0) or {X=fromX, Y=fromY - baseThick / 2.0}
            LineData._CachedSizeVec = FVector2D_ESP9 and FVector2D_ESP9(length, baseThick) or {X=length, Y=baseThick}
        else
            LineData._CachedPosVec.X = fromX; LineData._CachedPosVec.Y = fromY - baseThick / 2.0
            LineData._CachedSizeVec.X = length; LineData._CachedSizeVec.Y = baseThick
        end
        pcall(function()
            Slot:SetPosition(LineData._CachedPosVec)
            Slot:SetSize(LineData._CachedSizeVec)
        end)
        pcall(function() Widget:SetRenderAngle(angle) end)
    end
end

function PlayerMapMarker.RemoveSnapLine(KeyStr)
    local LineData = PlayerMapMarker.SnapLineWidgets[KeyStr]
    if LineData then
        -- Multi-layer: destroy all layer widgets
        if LineData.Layers then
            for _, layer in ipairs(LineData.Layers) do
                if layer.Widget and slua.isValid(layer.Widget) then
                    pcall(function() layer.Widget:RemoveFromParent() layer.Widget:ConditionalBeginDestroy() end)
                end
            end
        elseif LineData.Widget and slua.isValid(LineData.Widget) then
            pcall(function() LineData.Widget:RemoveFromParent() LineData.Widget:ConditionalBeginDestroy() end)
        end
    end
    -- Always clear the record, including invalid/stale widget handles.
    PlayerMapMarker.SnapLineWidgets[KeyStr] = nil
end

function PlayerMapMarker.RemoveESPWidget(Widget, KeyStr)
    if not Widget then return end
    local Container = Widget.Container or Widget
    pcall(function()
        local ptr = tostring(Container)
        PlayerMapMarker.ESPWidgetPtrs[ptr] = nil
        Container:RemoveFromParent()
        Container:ConditionalBeginDestroy()
    end)
    if KeyStr then
        PlayerMapMarker.RemoveSnapLine(KeyStr)
        if PlayerMapMarker.RemoveSkeletonLines then
            PlayerMapMarker.RemoveSkeletonLines(KeyStr)
        end
    end
end

function PlayerMapMarker.ClearAllSnapLines()
    for KeyStr, LineData in pairs(PlayerMapMarker.SnapLineWidgets) do
        if LineData then
            if LineData.Layers then
                for _, layer in ipairs(LineData.Layers) do
                    if layer.Widget and slua.isValid(layer.Widget) then
                        pcall(function() layer.Widget:RemoveFromParent() layer.Widget:ConditionalBeginDestroy() end)
                    end
                end
            elseif LineData.Widget and slua.isValid(LineData.Widget) then
                pcall(function() LineData.Widget:RemoveFromParent() LineData.Widget:ConditionalBeginDestroy() end)
            end
        end
    end
    PlayerMapMarker.SnapLineWidgets = {}
end

-- ============================================================
function PlayerMapMarker.ScreenPixelToCanvasLocalRaw(PC, screenX, screenY)
    local scaleX = PlayerMapMarker._CanvasScaleX or 1.0
    local scaleY = PlayerMapMarker._CanvasScaleY or 1.0
    local offsetX = PlayerMapMarker._CanvasOffsetX or 0
    local offsetY = PlayerMapMarker._CanvasOffsetY or 0
    return screenX * scaleX + offsetX, screenY * scaleY + offsetY
end

function PlayerMapMarker.ProjectWorldToCanvasLocalRaw(PC, WorldLoc)
    if not IsValid_ESP9(PC) or not WorldLoc then return false, 0, 0 end

    if not PlayerMapMarker._tempScreenPixelPos then
        PlayerMapMarker._tempScreenPixelPos = FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0, Y=0}
    end
    local tempPos = PlayerMapMarker._tempScreenPixelPos

    local bOK = false
    pcall(function()
        local res = PC:ProjectWorldLocationToScreen(WorldLoc, tempPos, true)
        if res == true or res == 1 then bOK = true end
    end)

    if not bOK or (tempPos.X == 0 and tempPos.Y == 0) then return false, 0, 0 end

    local canvasX, canvasY = PlayerMapMarker.ScreenPixelToCanvasLocalRaw(PC, tempPos.X, tempPos.Y)
    return true, canvasX, canvasY
end

function PlayerMapMarker.GetBoneLocationWithFallback(Character, PrimaryBoneName)
    if not IsValid_ESP9(Character) or not PrimaryBoneName then return nil end

    if Character._cachedBoneNames and Character._cachedBoneNames[PrimaryBoneName] then
        local cachedName = Character._cachedBoneNames[PrimaryBoneName]
        local loc = nil
        pcall(function()
            local Mesh = PlayerMapMarker.GetCharacterMesh(Character)
            if Mesh and Game:IsValid(Mesh) then
                if Mesh.GetSocketLocation then loc = Mesh:GetSocketLocation(cachedName)
                elseif Mesh.GetBoneLocation then loc = Mesh:GetBoneLocation(cachedName) end
            end
        end)
        if loc then return loc end
    end

    local fallbacks = PlayerMapMarker.BoneNameFallbacks[PrimaryBoneName] or {PrimaryBoneName}
    for _, bname in ipairs(fallbacks) do
        local loc = nil
        pcall(function()
            local Mesh = PlayerMapMarker.GetCharacterMesh(Character)
            if Mesh and Game:IsValid(Mesh) then
                if Mesh.GetSocketLocation then loc = Mesh:GetSocketLocation(bname)
                elseif Mesh.GetBoneLocation then loc = Mesh:GetBoneLocation(bname) end
            end
        end)
        if loc then
            if not Character._cachedBoneNames then Character._cachedBoneNames = {} end
            Character._cachedBoneNames[PrimaryBoneName] = bname
            return loc
        end
    end
    return nil
end

function PlayerMapMarker.GetCharacterMesh(Character)
    if not IsValid_ESP9(Character) then return nil end
    local Mesh = nil
    pcall(function() if Character.Mesh and Game:IsValid(Character.Mesh) then Mesh = Character.Mesh end end)
    if not Mesh then pcall(function() local SkeletalMeshCompClass = import("/Script/Engine.SkeletalMeshComponent") Mesh = Character:GetComponentByClass(SkeletalMeshCompClass) end) end
    return Mesh
end

function PlayerMapMarker.IsPlayerVisible(PC, Character)
    if not IsValid_ESP9(PC) or not IsValid_ESP9(Character) then return false end
    local now = os.clock()
    if Character._lastVisTime and (now - Character._lastVisTime) < 0.15 then
        return Character._cachedIsVisible or false
    end
    Character._lastVisTime = now

    local bVis = false
    pcall(function()
        if PC.LineOfSightTo then
            if not PlayerMapMarker._ZeroVector then
                local VT = FVector_ESP9 or import("/Script/CoreUObject.Vector")
                if VT then PlayerMapMarker._ZeroVector = VT(0, 0, 0) end
            end
            bVis = PC:LineOfSightTo(Character, PlayerMapMarker._ZeroVector, false)
        end
    end)
    Character._cachedIsVisible = bVis
    return bVis
end

function PlayerMapMarker.CreateSkeletonLineWidget()
    if not PlayerMapMarker.ESPCanvas or not Game:IsValid(PlayerMapMarker.ESPCanvas) then return nil end

    local Border = nil
    pcall(function() Border = CGame:NewObjectFromPath("/Script/UMG.Border", PlayerMapMarker.ESPCanvas) end)
    if not Border or not slua.isValid(Border) then return nil end

    pcall(function() Border.RenderTransformPivot = FVector2D_ESP9 and FVector2D_ESP9(0.0, 0.5) or {X=0, Y=0.5} end)
    pcall(function() Border:SetRenderTransformPivot(FVector2D_ESP9 and FVector2D_ESP9(0.0, 0.5) or {X=0, Y=0.5}) end)

    local Slot = nil
    pcall(function()
        Slot = PlayerMapMarker.ESPCanvas:AddChildToCanvas(Border)
        if Slot then Slot:SetAutoSize(false) Slot:SetZOrder(5) end
    end)

    return {
        Widget = Border, Slot = Slot,
        posVec = FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0, Y=0},
        sizeVec = FVector2D_ESP9 and FVector2D_ESP9(0, 0) or {X=0, Y=0},
        lastFromX = -99999, lastFromY = -99999,
        lastToX = -99999, lastToY = -99999
    }
end

function PlayerMapMarker.UpdateSkeletonLines(KeyStr, Character, PC, bVisible, TeamColor, bPlayerOnScreen, charLoc)
    if not PlayerMapMarker.bUseSkeleton then return end
    if not PlayerMapMarker.ESPCanvas or not Game:IsValid(PlayerMapMarker.ESPCanvas) then return end

    local PlayerBones = PlayerMapMarker.SkeletonWidgets[KeyStr]

    if not bVisible or not IsValid_ESP9(Character) or not IsValid_ESP9(PC) then
        if PlayerBones then
            for _, LineData in ipairs(PlayerBones) do
                if LineData and LineData.Widget and slua.isValid(LineData.Widget) then
                    LineData.Widget:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed)
                    LineData.Widget._isSelfHitTestVisible = false
                end
            end
        end
        return
    end

    if not charLoc then charLoc = PlayerMapMarker.GetESPLocation(Character) end
    if not charLoc then return end

    if bPlayerOnScreen == nil then
        local bOnScreen, _, _ = PlayerMapMarker.ProjectWorldToCanvasLocalRaw(PC, charLoc)
        bPlayerOnScreen = bOnScreen
    end

    if not bPlayerOnScreen then
        if PlayerBones then
            for _, LineData in ipairs(PlayerBones) do
                if LineData and LineData.Widget and slua.isValid(LineData.Widget) then
                    LineData.Widget:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed)
                    LineData.Widget._isSelfHitTestVisible = false
                end
            end
        end
        return
    end

    local dist = 0
    local myLoc = PlayerMapMarker._CachedMyLoc or PlayerMapMarker.GetMyLocation()
    if myLoc and charLoc then
        local dx = (charLoc.X or 0) - (myLoc.X or 0)
        local dy = (charLoc.Y or 0) - (myLoc.Y or 0)
        local dz = (charLoc.Z or 0) - (myLoc.Z or 0)
        dist = math.sqrt(dx * dx + dy * dy + dz * dz)
    end

    if PlayerMapMarker.SkeletonMaxDistance and PlayerMapMarker.SkeletonMaxDistance > 0 then
        if dist > PlayerMapMarker.SkeletonMaxDistance then
            if PlayerBones then
                for _, LineData in ipairs(PlayerBones) do
                    if LineData and LineData.Widget and slua.isValid(LineData.Widget) then
                        LineData.Widget:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed)
                        LineData.Widget._isSelfHitTestVisible = false
                    end
                end
            end
            return
        end
    end

    if not PlayerBones then
        PlayerBones = {}
        PlayerMapMarker.SkeletonWidgets[KeyStr] = PlayerBones
    end

    local lineColor = nil
    if PlayerMapMarker.bUseVisibilityColor then
        local bTargetVisible = PlayerMapMarker.IsPlayerVisible(PC, Character)
        if bTargetVisible then lineColor = PlayerMapMarker.SkeletonVisibleColor or FLinearColor_ESP9(1.0, 0.85, 0.0, 0.8)
        else lineColor = PlayerMapMarker.SkeletonCoverColor or FLinearColor_ESP9(0.9, 0.0, 0.0, 0.6) end
    else
        lineColor = PlayerMapMarker.SkeletonColor or TeamColor or FLinearColor_ESP9(1.0, 1.0, 1.0, PlayerMapMarker.SkeletonOpacity or 0.8)
    end

    local cache = PlayerMapMarker._StaticBoneLocCache
    for k in pairs(cache) do cache[k] = nil end

    local lineIndex = 0
    local thickness = PlayerMapMarker.SkeletonThickness or 1.2

    for _, chain in ipairs(PlayerMapMarker.SkeletonChains) do
        local lastCanvasX, lastCanvasY = nil, nil
        for _, boneName in ipairs(chain) do
            local boneWorldLoc = cache[boneName]
            if boneWorldLoc == nil then
                boneWorldLoc = PlayerMapMarker.GetBoneLocationWithFallback(Character, boneName) or false
                cache[boneName] = boneWorldLoc
            end
            if boneWorldLoc == false then boneWorldLoc = nil end

            local currentCanvasX, currentCanvasY = nil, nil
            if boneWorldLoc then
                local bOnScreen, cX, cY = PlayerMapMarker.ProjectWorldToCanvasLocalRaw(PC, boneWorldLoc)
                if bOnScreen then
                    currentCanvasX = cX
                    currentCanvasY = cY
                end
            end

            if lastCanvasX and currentCanvasX then
                lineIndex = lineIndex + 1
                local LineData = PlayerBones[lineIndex]
                if not LineData or not LineData.Widget or not slua.isValid(LineData.Widget) then
                    LineData = PlayerMapMarker.CreateSkeletonLineWidget()
                    if LineData then PlayerBones[lineIndex] = LineData end
                end

                if LineData and LineData.Widget and LineData.Slot then
                    local Widget = LineData.Widget
                    local Slot = LineData.Slot

                    if Widget._cachedColor ~= lineColor then
                        Widget:SetBrushColor(lineColor)
                        Widget._cachedColor = lineColor
                    end

                    if not Widget._isSelfHitTestVisible then
                        Widget:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible)
                        Widget._isSelfHitTestVisible = true
                    end

                    local fromX = lastCanvasX
                    local fromY = lastCanvasY
                    local toX = currentCanvasX
                    local toY = currentCanvasY

                    local threshold = 0.15
                    if dist > 8000 then threshold = 0.8 elseif dist > 4000 then threshold = 0.4 end

                    if math.abs(fromX - LineData.lastFromX) > threshold or
                       math.abs(fromY - LineData.lastFromY) > threshold or
                       math.abs(toX - LineData.lastToX) > threshold or
                       math.abs(toY - LineData.lastToY) > threshold then

                        LineData.lastFromX = fromX
                        LineData.lastFromY = fromY
                        LineData.lastToX = toX
                        LineData.lastToY = toY

                        local dx = toX - fromX
                        local dy = toY - fromY
                        local length = math.sqrt(dx * dx + dy * dy)
                        local angle_rad = (math.atan2 and math.atan2(dy, dx)) or math.atan(dy, dx)
                        local angle = angle_rad * 57.29577951308232

                        local pVec = LineData.posVec
                        pVec.X = fromX; pVec.Y = fromY - thickness / 2.0
                        Slot:SetPosition(pVec)

                        local sVec = LineData.sizeVec
                        sVec.X = length; sVec.Y = thickness
                        Slot:SetSize(sVec)

                        Widget:SetRenderAngle(angle)
                    end
                end
            end
            lastCanvasX = currentCanvasX
            lastCanvasY = currentCanvasY
        end
    end

    for i = lineIndex + 1, #PlayerBones do
        local LineData = PlayerBones[i]
        if LineData and LineData.Widget and slua.isValid(LineData.Widget) then
            LineData.Widget:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed)
            LineData.Widget._isSelfHitTestVisible = false
        end
    end
end

function PlayerMapMarker.RemoveSkeletonLines(KeyStr)
    local PlayerBones = PlayerMapMarker.SkeletonWidgets[KeyStr]
    if PlayerBones then
        for _, LineData in ipairs(PlayerBones) do
            if LineData and LineData.Widget and slua.isValid(LineData.Widget) then
                pcall(function()
                    LineData.Widget:RemoveFromParent()
                    LineData.Widget:ConditionalBeginDestroy()
                end)
            end
        end
        PlayerMapMarker.SkeletonWidgets[KeyStr] = nil
    end
end

function PlayerMapMarker.ClearAllSkeletonLines()
    for KeyStr, PlayerBones in pairs(PlayerMapMarker.SkeletonWidgets) do
        for _, LineData in ipairs(PlayerBones) do
            if LineData and LineData.Widget and slua.isValid(LineData.Widget) then
                pcall(function()
                    LineData.Widget:RemoveFromParent()
                    LineData.Widget:ConditionalBeginDestroy()
                end)
            end
        end
    end
    PlayerMapMarker.SkeletonWidgets = {}
end

function PlayerMapMarker.ClearAllESP()
    RedBoxOverlay.Stop()
    for KeyStr, Data in pairs(PlayerMapMarker.ESPWidgets) do
        PlayerMapMarker.RemoveESPWidget(Data.Widget, KeyStr)
    end
    PlayerMapMarker.ESPWidgets = {}
    PlayerMapMarker.ESPWidgetPtrs = {}
    PlayerMapMarker.ClearAllSnapLines()
    PlayerMapMarker.ClearAllSkeletonLines()
    PlayerMapMarker.ESPCanvas = nil
    PlayerMapMarker._OBHeadWidgetClass = nil
    PlayerMapMarker._OBHeadWidgetLoadFailed = false
    PlayerMapMarker._cachedViewportW = 1920
    PlayerMapMarker._cachedViewportH = 1080
end

function PlayerMapMarker.UpdateESP(AllPlayers, MyLoc)
    if not PlayerMapMarker.bUseScreenESP then return end

    PlayerMapMarker.bUseSnapLines = _G.Mod_ESP_ShowSnapline
    PlayerMapMarker.bUseSkeleton = false

    if not PlayerMapMarker.InitESPCanvas() then return end
    if PlayerMapMarker._OBHeadWidgetLoadFailed then return end

    local PC = PlayerMapMarker.GetMyPlayerController()
    if IsValid_ESP9(PC) then PlayerMapMarker.UpdateCanvasTransform(PC) end

    local fromX, fromY = 0, 0
    if PlayerMapMarker.bUseSnapLines and IsValid_ESP9(PC) then
        fromX, fromY = PlayerMapMarker.GetSnapLineStartPos(PC)
    end

    local MyKey = PlayerMapMarker.GetMyPlayerKey()
    local SeenKeys = {}
    local MyChar = nil
    pcall(function()
        local GDP = PlayerMapMarker.GetGameplayData()
        if GDP and GDP.GetLocalCharacter then MyChar = GDP.GetLocalCharacter()
        else if PC and PC.GetPawn then MyChar = PC:GetPawn() end end
    end)

    local MyTeamID = PlayerMapMarker.GetTeamID(MyChar)

    for PlayerKey, Character in pairs(AllPlayers) do
        if IsValid_ESP9(Character) then
            local bIsMe = PlayerMapMarker.IsMe(Character, PlayerKey, MyKey)
            local bIsAI = PlayerMapMarker.IsAI(Character)
            local KeyStr = tostring(PlayerKey)
            local Name = PlayerMapMarker.GetPlayerName(Character)
            local Loc = PlayerMapMarker.GetESPLocation(Character)
            local DistStr = ""
            if MyLoc and Loc then DistStr = PlayerMapMarker.GetDistanceString(MyLoc, Loc) end

            local bSkip = false
            if bIsMe and not PlayerMapMarker.bIncludeMe then bSkip = true end
            if bIsAI and not PlayerMapMarker.bIncludeAI then bSkip = true end

            local TeamID = PlayerMapMarker.GetTeamID(Character)
            if MyTeamID ~= nil and TeamID == MyTeamID and not bIsMe then bSkip = true end

            local bIsAlive = PlayerMapMarker.IsAlive(Character)

            if not bSkip and Loc then
                SeenKeys[KeyStr] = true
                local ESPData = PlayerMapMarker.ESPWidgets[KeyStr]

                local Text = ""
                if _G.Mod_ESP_ShowName then Text = Name end
                if _G.Mod_ESP_ShowDistance and DistStr ~= "" then
                    if Text ~= "" then Text = string.format("%s [%s]", Text, DistStr) else Text = string.format("[%s]", DistStr) end
                end

                local bOnScreen, CanvasPos = PlayerMapMarker.ProjectWorldToCanvasLocal(PC, Loc)

                if not ESPData then
                    local Widget = PlayerMapMarker.CreateESPWidget()
                    if Widget then
                        PlayerMapMarker.ESPWidgets[KeyStr] = { Widget = Widget, Character = Character, Name = Name, LastDistStr = DistStr, TeamID = TeamID }
                        PlayerMapMarker.UpdateESPText(Widget, Text)
                        if bIsAlive then
                            PlayerMapMarker.UpdateESPPositionWithPC(Widget, Loc, PC, CanvasPos)
                            PlayerMapMarker.ApplyTeamColor(Widget, TeamID)
                            local HP = Character.Health or 0
                            local MaxHP = Character.MaxHealth or 120
                            local pct = 0
                            if HP > 0 and MaxHP > 0 then pct = HP / MaxHP; if pct > 1 then pct = 1 end; if pct < 0 then pct = 0 end end
                            PlayerMapMarker.UpdateESPHealth(Widget, pct)
                            PlayerMapMarker.AddWeaponIconToESP(Widget, Character)
                            if PlayerMapMarker.bUseSnapLines then
                                PlayerMapMarker.UpdateSnapLine(KeyStr, CanvasPos, bOnScreen, fromX, fromY)
                            else
                                PlayerMapMarker.RemoveSnapLine(KeyStr)
                            end
                            if PlayerMapMarker.bUseSkeleton then
                                PlayerMapMarker.UpdateSkeletonLines(KeyStr, Character, PC, true, PlayerMapMarker.GetTeamColor(TeamID), bOnScreen, Loc)
                            else
                                PlayerMapMarker.RemoveSkeletonLines(KeyStr)
                            end

                        else
                            local Container = Widget.Container or Widget
                            pcall(function() Container:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed) end)
                            PlayerMapMarker.UpdateESPHealth(Widget, 0)
                            PlayerMapMarker.RemoveSnapLine(KeyStr)
                            PlayerMapMarker.RemoveSkeletonLines(KeyStr)
                                            end
                    end
                else
                    ESPData.Character = Character
                    ESPData.Name = Name
                    ESPData.LastDistStr = DistStr
                    ESPData.TeamID = TeamID
                    PlayerMapMarker.ApplyTeamColor(ESPData.Widget, TeamID)
                    ESPData.Widget._LastESPText = nil
                    PlayerMapMarker.UpdateESPText(ESPData.Widget, Text)
                    PlayerMapMarker.UpdateESPPositionWithPC(ESPData.Widget, Loc, PC, CanvasPos)

                    local HP = Character.Health or 0
                    local MaxHP = Character.MaxHealth or 120
                    local pct = 0
                    if HP > 0 and MaxHP > 0 then pct = HP / MaxHP; if pct > 1 then pct = 1 end; if pct < 0 then pct = 0 end end
                    PlayerMapMarker.UpdateESPHealth(ESPData.Widget, pct)
                    PlayerMapMarker.AddWeaponIconToESP(ESPData.Widget, Character)

                    if PlayerMapMarker.bUseSnapLines then
                        PlayerMapMarker.UpdateSnapLine(KeyStr, CanvasPos, bOnScreen, fromX, fromY)
                    else
                        PlayerMapMarker.RemoveSnapLine(KeyStr)
                    end
                    if PlayerMapMarker.bUseSkeleton then
                        PlayerMapMarker.UpdateSkeletonLines(KeyStr, Character, PC, true, PlayerMapMarker.GetTeamColor(TeamID), bOnScreen, Loc)
                    else
                        PlayerMapMarker.RemoveSkeletonLines(KeyStr)
                    end

                end
            end
        end
    end

    for KeyStr, Data in pairs(PlayerMapMarker.ESPWidgets) do
        if not SeenKeys[KeyStr] then
            PlayerMapMarker.RemoveESPWidget(Data.Widget, KeyStr)
            PlayerMapMarker.ESPWidgets[KeyStr] = nil
        end
    end
    -- Remove any line whose target record no longer exists; this prevents stale left-side flicker.
    for KeyStr in pairs(PlayerMapMarker.SnapLineWidgets) do
        if not PlayerMapMarker.ESPWidgets[KeyStr] then PlayerMapMarker.RemoveSnapLine(KeyStr) end
    end
end

function PlayerMapMarker.UpdateESPLight()
    if RedBoxOverlay and RedBoxOverlay.bActive then RedBoxOverlay.UpdatePosition() end
    if not PlayerMapMarker.bUseScreenESP then return end

    PlayerMapMarker.bUseSnapLines = _G.Mod_ESP_ShowSnapline
    PlayerMapMarker.bUseSkeleton = false

    if not PlayerMapMarker.ESPCanvas or not Game:IsValid(PlayerMapMarker.ESPCanvas) then return end

    local PC = PlayerMapMarker.GetMyPlayerController()
    if not IsValid_ESP9(PC) then return end

    PlayerMapMarker.UpdateCanvasTransform(PC)

    local fromX, fromY = 0, 0
    if PlayerMapMarker.bUseSnapLines then fromX, fromY = PlayerMapMarker.GetSnapLineStartPos(PC) end

    for KeyStr, ESPData in pairs(PlayerMapMarker.ESPWidgets) do
        local Widget = ESPData.Widget
        local Character = ESPData.Character
        local Container = Widget and (Widget.Container or Widget)
        local bWidgetValid = false
        pcall(function() bWidgetValid = Container and slua.isValid(Container) end)

        if Widget and bWidgetValid and Character and IsValid_ESP9(Character) then
            local bIsAlive = PlayerMapMarker.IsAlive(Character)
            if not bIsAlive then
                pcall(function() Container:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed) end)
                PlayerMapMarker.RemoveSnapLine(KeyStr)
                PlayerMapMarker.RemoveSkeletonLines(KeyStr)
                    else
                local bShowAnyUI = _G.Mod_ESP_ShowName or _G.Mod_ESP_ShowDistance or _G.Mod_ESP_ShowHealthBar or _G.Mod_ESP_ShowTeamColor or _G.Mod_ESP_ShowWeaponIcon
                if bShowAnyUI then
                    pcall(function() Container:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end)
                else
                    pcall(function() Container:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed) end)
                end

                local Loc = PlayerMapMarker.GetESPLocation(Character)
                if Loc then
                    local bOnScreen, CanvasPos = PlayerMapMarker.ProjectWorldToCanvasLocal(PC, Loc)
                    PlayerMapMarker.UpdateESPPositionWithPC(Widget, Loc, PC, CanvasPos)

                    if PlayerMapMarker.bUseSnapLines then PlayerMapMarker.UpdateSnapLine(KeyStr, CanvasPos, bOnScreen, fromX, fromY)
                    else PlayerMapMarker.RemoveSnapLine(KeyStr) end

                    if PlayerMapMarker.bUseSkeleton then
                        PlayerMapMarker.UpdateSkeletonLines(KeyStr, Character, PC, true, PlayerMapMarker.GetTeamColor(ESPData.TeamID), bOnScreen, Loc)
                    else
                        PlayerMapMarker.RemoveSkeletonLines(KeyStr)
                    end

                else
                    PlayerMapMarker.RemoveSnapLine(KeyStr)
                    PlayerMapMarker.RemoveSkeletonLines(KeyStr)
                            end
            end
        end
    end
end

function PlayerMapMarker.UpdateESPDistances()
    if not PlayerMapMarker.bUseScreenESP then return end

    local MyLoc = PlayerMapMarker.GetMyLocation()
    if not MyLoc then return end

    local PC = PlayerMapMarker.GetMyPlayerController()
    if not IsValid_ESP9(PC) then return end

    PlayerMapMarker.UpdateCanvasTransform(PC)

    for KeyStr, ESPData in pairs(PlayerMapMarker.ESPWidgets) do
        local Character = ESPData.Character
        local Widget = ESPData.Widget
        local Container = Widget and (Widget.Container or Widget)
        local bWidgetValid = false
        pcall(function() bWidgetValid = Container and slua.isValid(Container) end)

        if Character and IsValid_ESP9(Character) and Widget and bWidgetValid then
            local Loc = PlayerMapMarker.GetESPLocation(Character)
            if Loc then
                local Dist = PlayerMapMarker.CalcDistance(MyLoc, Loc)
                ESPData.LastDistance = Dist

                if PlayerMapMarker.bShowDistance then
                    local DistStr = ""
                    local Meters = 0
                    if Dist then
                        Meters = Dist / 100
                        if Meters < 1000 then DistStr = string.format("%dm", math.floor(Meters))
                        else DistStr = string.format("%.1fkm", Meters / 1000) end
                    end

                    local Name = ESPData.Name or "Unknown"
                    local Text = ""
                    if _G.Mod_ESP_ShowName then Text = Name end
                    if _G.Mod_ESP_ShowDistance and DistStr ~= "" then
                        if Text ~= "" then Text = string.format("%s [%s]", Text, DistStr) else Text = string.format("[%s]", DistStr) end
                    end

                    ESPData.LastDistStr = DistStr
                    Widget._LastESPText = nil
                    PlayerMapMarker.UpdateESPText(Widget, Text)
                end
            end
        end
    end
end

function PlayerMapMarker.AddWeaponIconToESP(WidgetData, Character)
    if not WidgetData or not WidgetData.Container then return end
    if not _G.Mod_ESP_ShowWeaponIcon then return end

    pcall(function()
        local Container = WidgetData.Container
        if not Container or not slua.isValid(Container) then return end

        local winfo = Character and PlayerMapMarker.GetCharacterWeaponInfo(Character) or nil
        if not winfo or not winfo.WeaponID or winfo.WeaponID == 0 then return end

        if WidgetData._LastWeaponID == winfo.WeaponID and WidgetData._WeaponIconApplied then return end
        WidgetData._LastWeaponID = winfo.WeaponID
        WidgetData._WeaponIconApplied = true
    end)
end

function PlayerMapMarker.ScanAndUpdate()
    local AllChars = PlayerMapMarker.GetAllCharacters()
    if not AllChars then RedBoxOverlay.SetCounts(0, 0) return 0 end

    local MyKey = PlayerMapMarker.GetMyPlayerKey()
    local MyLoc = PlayerMapMarker.GetMyLocation()
    local MyChar = nil
    pcall(function()
        local GDP = PlayerMapMarker.GetGameplayData()
        if GDP and GDP.GetLocalCharacter then MyChar = GDP.GetLocalCharacter()
        else local PC = PlayerMapMarker.GetMyPlayerController() if PC and PC.GetPawn then MyChar = PC:GetPawn() end end
    end)

    local MyTeamID = PlayerMapMarker.GetTeamID(MyChar)
    local realPlayers = 0
    local botPlayers = 0

    for PlayerKey, Character in pairs(AllChars) do
        if IsValid_ESP9(Character) then
            local bIsMe = PlayerMapMarker.IsMe(Character, PlayerKey, MyKey)
            local bIsAI = PlayerMapMarker.IsAI(Character)
            local bIsAlive = PlayerMapMarker.IsAlive(Character)

            if bIsAlive and not bIsMe then
                local bIsMyTeam = false
                if MyTeamID ~= nil then
                    local targetTeamID = PlayerMapMarker.GetTeamID(Character)
                    if targetTeamID == MyTeamID then bIsMyTeam = true end
                end
                if not bIsMyTeam then
                    if bIsAI then botPlayers = botPlayers + 1
                    else realPlayers = realPlayers + 1 end
                end
            end
        end
    end

    if _G.Mod_ESP_ShowPlayerCount then
        if RedBoxOverlay.bActive then RedBoxOverlay.SetCounts(realPlayers, botPlayers)
        else RedBoxOverlay.Start() end
    else
        if RedBoxOverlay.bActive then RedBoxOverlay.Stop() end
    end

    if PlayerMapMarker.bUseScreenESP then
        PlayerMapMarker.UpdateESP(AllChars, MyLoc)
    end

    return 0
end

function PlayerMapMarker.AttachTimers()
    pcall(function()
        local pc = PlayerMapMarker.GetMyPlayerController()
        if not slua.isValid(pc) or not pc.AddGameTimer then return end
        if PlayerMapMarker._TimersPC == pc then return end
        PlayerMapMarker._TimersPC = pc

        pcall(function() pc:AddGameTimer(PlayerMapMarker.nUpdateInterval or 0.5, true, function() if PlayerMapMarker.bActive then pcall(function() PlayerMapMarker.ScanAndUpdate() end) end end) end)
        pcall(function() pc:AddGameTimer(PlayerMapMarker._LightUpdateInterval or 0.02, true, function() if PlayerMapMarker.bActive then pcall(function() PlayerMapMarker.UpdateESPLight() end) end end) end)
        pcall(function() pc:AddGameTimer(PlayerMapMarker._DistanceUpdateInterval or 0.1, true, function() if PlayerMapMarker.bActive and PlayerMapMarker.bUseScreenESP and PlayerMapMarker.bShowDistance then pcall(function() PlayerMapMarker.UpdateESPDistances() end) end end) end)
    end)
end

function PlayerMapMarker.Start()
    if PlayerMapMarker.bActive then return end
    PlayerMapMarker.bActive = true
    PlayerMapMarker._FrameCount = 0
    PlayerMapMarker.ScanAndUpdate()
    PlayerMapMarker.AttachTimers()
end

function PlayerMapMarker.Stop()
    PlayerMapMarker.bActive = false
    PlayerMapMarker._FrameCount = 0
    PlayerMapMarker.ClearAllESP()
end

_G.PlayerMapMarker = PlayerMapMarker

-- ==================== ESP :: esp_cornerbox.lua ====================
--[[============================================================
  ESP PACK  |  esp_cornerbox.lua
  Anime Corner Box ESP — صناديق زوايا (بدون رسم كامل البوكس)
  مقتلع حرفيًا. بيعطي: _G.ESP  (ESP.Start / ESP.Stop / ESP.Tick)
  بوابته: _G.Mod_ESP_ShowTeamColor  (بيضبطها esp_config تلقائيًا)
  ============================================================]]--

-- ============================================================
-- ANIME CORNER BOX ESP (Clean - Only Corners)
-- ============================================================
local FVector2D = _G.FVector2D or import("Vector2D")
local FLinearColor = _G.FLinearColor or import("LinearColor")
local SlateBlueprintLibrary = nil
local WidgetLayoutLibrary = nil
pcall(function() SlateBlueprintLibrary = import("SlateBlueprintLibrary") end)
pcall(function() WidgetLayoutLibrary = import("WidgetLayoutLibrary") end)

local function ESPValid(obj)
  if obj == nil then return false end
  local ok, v = pcall(function() return slua.isValid(obj) end)
  return ok and v == true
end

local function ESPV2(x, y)
  if FVector2D then return FVector2D(x, y) end
  return { X = x, Y = y }
end

local function ESPMKC(r, g, b, a)
  if FLinearColor then return FLinearColor(r, g, b, a) end
  return { R = r, G = g, B = b, A = a }
end

local CFG = {
  MaxDistance = 18000,
  MaxTracked = 8,
  ScreenMargin = 220,
  CornerThickness = 1.0,
  CornerLen = 0.28,
  CornerMin = 6,
  CornerMax = 28,
  BoxMinWidth = 22,
  BoxMaxWidth = 320,
  BoxMinHeight = 14,
  BoxWidthFactor = 0.62,
  HeadExtra = 0.06,
  FootExtra = 0.02,
  DeadZone = 0.5,
  SizeHyst = 2.0,
}

local C_WHITE = ESPMKC(0.0, 1.0, 0.0, 1.0)

local function RND(v)
  if v ~= v then return 0 end
  return math.floor(v + 0.5)
end

local ESP = {}
ESP.Canvas = nil
ESP.Corners = {}
ESP.EnemyCache = {}
ESP.ScaleX = 1.0
ESP.ScaleY = 1.0
ESP.OffsetX = 0.0
ESP.OffsetY = 0.0
ESP.ViewW = 1920
ESP.ViewH = 1080
ESP.ScanInterval = 0.7
ESP.LightInterval = 0.10
ESP.TransformInterval = 0.85
ESP.LastScan = -999.0
ESP.LastTransform = -999.0
ESP.LastWorld = nil
ESP.bActive = false

function ESP.GetGameplayData()
  if ESP._GDP then return ESP._GDP end
  local ok, GDP = pcall(function() return require("GameLua.GameCore.Data.GameplayData") end)
  if ok and GDP then ESP._GDP = GDP return GDP end
  return nil
end

function ESP.GetController()
  local pc = nil
  pcall(function()
    local GDP = ESP.GetGameplayData()
    if GDP and GDP.GetPlayerController then pc = GDP.GetPlayerController() end
  end)
  if not ESPValid(pc) then
    pcall(function()
      if slua_GameFrontendHUD then pc = slua_GameFrontendHUD:GetPlayerController() end
    end)
  end
  return ESPValid(pc) and pc or nil
end

function ESP.GetLocalCharacter()
  local c = nil
  pcall(function()
    local GDP = ESP.GetGameplayData()
    if GDP then
      if GDP.GetPlayerCharacter then c = GDP.GetPlayerCharacter() end
      if not ESPValid(c) and GDP.GetLocalCharacter then c = GDP.GetLocalCharacter() end
    end
  end)
  if not ESPValid(c) then
    local pc = ESP.GetController()
    pcall(function() if pc and pc.GetPawn then c = pc:GetPawn() end end)
  end
  return ESPValid(c) and c or nil
end

function ESP.GetTeamID(Character)
  if not ESPValid(Character) then return nil end
  local id = nil
  pcall(function() if Character.GetTeamID then id = Character:GetTeamID() end end)
  if id == nil then pcall(function() id = Character.TeamID end) end
  if id == nil then
    local ps = nil
    pcall(function()
      if Character.GetPlayerStateSafety then ps = Character:GetPlayerStateSafety()
      elseif Character.GetPlayerState then ps = Character:GetPlayerState() end
    end)
    if not ESPValid(ps) then pcall(function() ps = Character.PlayerState end) end
    if ESPValid(ps) then
      pcall(function() if ps.GetTeamID then id = ps:GetTeamID() end end)
      if id == nil then pcall(function() id = ps.TeamID end) end
    end
  end
  return id
end

function ESP.IsAlive(Character)
  if not ESPValid(Character) then return false end
  local alive = nil
  pcall(function() if Character.IsAlive then alive = Character:IsAlive() end end)
  if type(alive) == "boolean" then return alive end
  local hp = nil
  pcall(function() hp = Character.Health end)
  if type(hp) ~= "number" then pcall(function() hp = Character.HP end) end
  if type(hp) == "number" then return hp > 0 end
  return true
end

function ESP.GetPlayerKey(Character)
  local key = nil
  pcall(function() if Character.GetPlayerKey then key = Character:GetPlayerKey() end end)
  if key == nil then pcall(function() key = Character.PlayerKey end) end
  return tostring(key or Character)
end

function ESP.ActorLocation(Character)
  local loc = nil
  if not ESPValid(Character) then return nil end
  pcall(function()
    if Character.K2_GetActorLocation then loc = Character:K2_GetActorLocation()
    elseif Game and Game.GetActorLocation then loc = Game:GetActorLocation(Character) end
  end)
  return loc
end

function ESP.DistMeters(a, b)
  if not a or not b then return math.huge end
  local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
  return math.sqrt(dx * dx + dy * dy + dz * dz) / 100.0
end

function ESP.GetVerticalBounds(Character)
  if not ESPValid(Character) then return nil, nil end
  local center, halfHeight = nil, nil
  local capsule = nil
  pcall(function()
    if Character.GetCapsuleComponent then capsule = Character:GetCapsuleComponent()
    elseif Character.CapsuleComponent then capsule = Character.CapsuleComponent end
  end)
  if capsule and ESPValid(capsule) then
    pcall(function()
      if capsule.K2_GetComponentLocation then center = capsule:K2_GetComponentLocation()
      elseif capsule.GetComponentLocation then center = capsule:GetComponentLocation() end
      if capsule.GetScaledCapsuleHalfHeight then halfHeight = capsule:GetScaledCapsuleHalfHeight()
      elseif capsule.GetUnscaledCapsuleHalfHeight then halfHeight = capsule:GetUnscaledCapsuleHalfHeight()
      elseif capsule.CapsuleHalfHeight then halfHeight = capsule.CapsuleHalfHeight end
    end)
  end
  if not center then
    pcall(function() if Character.K2_GetActorLocation then center = Character:K2_GetActorLocation() end end)
  end
  if not center then
    pcall(function() if Game and Game.GetActorLocation then center = Game:GetActorLocation(Character) end end)
  end
  if not center then return nil, nil end
  if not halfHeight or halfHeight < 10 or halfHeight > 200 then
    halfHeight = 85
    pcall(function()
      if Character.bIsCrouched then halfHeight = 60 end
      if Character.IsProne and Character:IsProne() then halfHeight = 25 end
    end)
  end
  return center, halfHeight
end

function ESP.GetHeadFeet(Character)
  local center, half = ESP.GetVerticalBounds(Character)
  if not center or not half then return nil, nil end
  local head = { X = center.X, Y = center.Y, Z = center.Z + half }
  local feet = { X = center.X, Y = center.Y, Z = center.Z - half }
  return head, feet
end

function ESP.Now()
  local t = nil
  pcall(function()
    local w = (slua and slua.getWorld and slua.getWorld()) or nil
    if GameplayStaticsESP and w and GameplayStaticsESP.GetRealTimeSeconds then
      t = GameplayStaticsESP.GetRealTimeSeconds(w)
    end
  end)
  if tonumber(t) then return tonumber(t) end
  pcall(function() if os and os.clock then t = os.clock() end end)
  return tonumber(t) or 0.0
end

function ESP.World()
  local w = nil
  pcall(function() if slua and slua.getWorld then w = slua.getWorld() end end)
  return w
end

function ESP.GetCanvas()
  if ESPValid(ESP.Canvas) then return ESP.Canvas end
  local root = nil
  pcall(function()
    local InGameUITools = require("GameLua.Mod.BaseMod.Common.UI.InGameUITools")
    if InGameUITools and InGameUITools.GetMainControlBaseUI then root = InGameUITools.GetMainControlBaseUI() end
  end)
  if not ESPValid(root) then return nil end
  local canvas = nil
  pcall(function()
    if ESPValid(root.CanvasPanel_0) then canvas = root.CanvasPanel_0
    elseif ESPValid(root.CanvasPanel_42) then canvas = root.CanvasPanel_42 end
  end)
  if ESPValid(canvas) then ESP.Canvas = canvas return canvas end
  return nil
end

function ESP.UpdateCanvasTransform(pc)
  local canvas = ESP.GetCanvas()
  if not ESPValid(canvas) then return false end
  local calibrated = false
  pcall(function()
    if SlateBlueprintLibrary and SlateBlueprintLibrary.AbsoluteToLocal then
      local geo = canvas:GetCachedGeometry()
      if geo then
        local p0 = SlateBlueprintLibrary.AbsoluteToLocal(geo, ESPV2(0, 0))
        local p1 = SlateBlueprintLibrary.AbsoluteToLocal(geo, ESPV2(100, 100))
        if p0 and p1 and tonumber(p0.X) and tonumber(p1.X) and p1.X ~= p0.X and p1.Y ~= p0.Y then
          ESP.ScaleX = (p1.X - p0.X) / 100.0
          ESP.ScaleY = (p1.Y - p0.Y) / 100.0
          ESP.OffsetX = p0.X
          ESP.OffsetY = p0.Y
          calibrated = true
        end
      end
    end
  end)
  if not calibrated then
    local scale = 1.0
    pcall(function()
      if WidgetLayoutLibrary and WidgetLayoutLibrary.GetViewportScale then
        local s = WidgetLayoutLibrary.GetViewportScale(pc)
        if tonumber(s) and s > 0 then scale = s end
      end
    end)
    ESP.ScaleX = 1.0 / scale
    ESP.ScaleY = 1.0 / scale
    ESP.OffsetX = 0.0
    ESP.OffsetY = 0.0
  end
  return true
end

function ESP.Viewport(pc)
  local w, h = 1920.0, 1080.0
  pcall(function()
    if pc and pc.GetViewportSize then
      local v = ESPV2(0, 0)
      pc:GetViewportSize(v)
      if v and tonumber(v.X) and v.X > 200 then w, h = v.X, v.Y end
    end
  end)
  return w, h
end

function ESP.Project(pc, worldLoc)
  if not pc or not worldLoc then return nil end
  local pix = ESPV2(0, 0)
  local ok = false
  pcall(function()
    local res = pc:ProjectWorldLocationToScreen(worldLoc, pix, true)
    ok = (res == true or res == 1 or (pix and (pix.X ~= 0 or pix.Y ~= 0)))
  end)
  if not ok then return nil end
  return ESPV2(pix.X * (ESP.ScaleX or 1.0) + (ESP.OffsetX or 0.0),
               pix.Y * (ESP.ScaleY or 1.0) + (ESP.OffsetY or 0.0)), pix
end

function ESP.NewLine(color, z)
  local canvas = ESP.GetCanvas()
  if not ESPValid(canvas) then return nil end
  local border = nil
  pcall(function() border = CGame:NewObjectFromPath("/Script/UMG.Border", canvas) end)
  if not ESPValid(border) then return nil end
  pcall(function()
    border:SetBrushColor(color)
    border:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible)
    border:SetRenderTransformPivot(ESPV2(0.0, 0.5))
  end)
  local slot = nil
  pcall(function() slot = canvas:AddChildToCanvas(border) end)
  if not slot then
    pcall(function() border:RemoveFromParent() end)
    return nil
  end
  pcall(function() slot:SetAutoSize(false) slot:SetZOrder(z or 30) end)
  return { Widget = border, Slot = slot }
end

function ESP.DrawLine(data, x1, y1, x2, y2, thickness)
  if not data or not ESPValid(data.Widget) or not data.Slot then return false end
  if x1 ~= x1 or y1 ~= y1 or x2 ~= x2 or y2 ~= y2 then return false end
  x1, y1, x2, y2 = RND(x1), RND(y1), RND(x2), RND(y2)
  local dz = CFG.DeadZone or 0.5
  if data.lx1 and data.th == thickness then
    if math.abs((data.lx1 or 0) - x1) < dz and math.abs((data.ly1 or 0) - y1) < dz
    and math.abs((data.lx2 or 0) - x2) < dz and math.abs((data.ly2 or 0) - y2) < dz then
      if data.hidden ~= true then return true end
    end
  end
  local dx, dy = x2 - x1, y2 - y1
  local len = math.sqrt(dx * dx + dy * dy)
  if len < 1 then
    ESP.Hide(data)
    return false
  end
  local angle = ((math.atan2 and math.atan2(dy, dx)) or math.atan(dy, dx)) * 180.0 / math.pi
  angle = math.floor(angle * 10 + 0.5) / 10
  len = RND(len)
  if data.lx1 == x1 and data.ly1 == y1 and data.lx2 == x2 and data.ly2 == y2 and data.th == thickness then
    if data.hidden == true then
      pcall(function() data.Widget:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end)
      data.hidden = false
    end
    return true
  end
  local ok = pcall(function()
    data.Slot:SetPosition(ESPV2(x1, y1 - thickness * 0.5))
    data.Slot:SetSize(ESPV2(len, thickness))
    data.Widget:SetRenderAngle(angle)
    data.Widget:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible)
  end)
  if ok then
    data.lx1, data.ly1, data.lx2, data.ly2, data.th = x1, y1, x2, y2, thickness
    data.hidden = false
  end
  return true
end

function ESP.Hide(data)
  if data and ESPValid(data.Widget) and data.hidden ~= true then
    pcall(function() data.Widget:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed) end)
    data.hidden = true
    data.lx1, data.ly1, data.lx2, data.ly2, data.th = nil, nil, nil, nil, nil
  end
end

function ESP.Destroy(data)
  if not data then return end
  local w = data.Widget or data.Container
  if ESPValid(w) then
    pcall(function() w:RemoveFromParent() end)
    pcall(function() w:ConditionalBeginDestroy() end)
  end
end

function ESP.EnsureCorner(key, idx, color)
  local t = ESP.Corners[key]
  if not t then t = {} ESP.Corners[key] = t end
  local d = t[idx]
  if d and ESPValid(d.Widget) then return d end
  d = ESP.NewLine(color or C_WHITE, 32)
  t[idx] = d
  return d
end

function ESP.HideTarget(key)
  local c = ESP.Corners[key]
  if c then for i = 1, 8 do ESP.Hide(c[i]) end end
end

function ESP.ReleaseTarget(key)
  local c = ESP.Corners[key]
  if c then for i = 1, 8 do ESP.Destroy(c[i]) end end
  ESP.Corners[key] = nil
end

function ESP.ResetWidgets()
  for _, t in pairs(ESP.Corners) do for _, d in pairs(t) do ESP.Destroy(d) end end
  ESP.Corners = {}
  ESP.Canvas = nil
  ESP.EnemyCache = {}
end

function ESP.Scan()
  local pc = ESP.GetController()
  local me = ESP.GetLocalCharacter()
  if not pc or not me then ESP.EnemyCache = {} return pc end
  local myLoc = ESP.ActorLocation(me)
  if not myLoc then ESP.EnemyCache = {} return pc end
  local myTeam = ESP.GetTeamID(me)
  local list = {}
  local pawns = nil
  pcall(function() if Game and Game.GetAllPlayerPawns then pawns = Game:GetAllPlayerPawns() end end)
  if pawns then
    for _, ch in pairs(pawns) do
      if ESPValid(ch) and ch ~= me and ESP.IsAlive(ch) then
        local team = ESP.GetTeamID(ch)
        if myTeam == nil or team == nil or tostring(team) ~= tostring(myTeam) then
          local loc = ESP.ActorLocation(ch)
          local dm = ESP.DistMeters(myLoc, loc)
          if dm * 100.0 <= (CFG.MaxDistance or 40000) then
            list[#list + 1] = { Character = ch, Key = ESP.GetPlayerKey(ch), Distance = dm }
          end
        end
      end
    end
  end
  table.sort(list, function(a, b) return (a.Distance or 99999) < (b.Distance or 99999) end)
  local trimmed = {}
  local maxR = CFG.MaxTracked or 16
  for i, it in ipairs(list) do
    if i > maxR then break end
    trimmed[#trimmed + 1] = it
  end
  ESP.EnemyCache = trimmed
  return pc
end

function ESP.Update()
  if not _G.Mod_ESP_ShowTeamColor then ESP.ResetWidgets() return end
  local world = ESP.World()
  if world ~= ESP.LastWorld then
    ESP.ResetWidgets()
    ESP.LastWorld = world
    ESP.LastScan = -999.0
    ESP.LastTransform = -999.0
  end
  local canvas = ESP.GetCanvas()
  if not canvas then return end
  local now = ESP.Now()
  local pc = ESP.GetController()
  if (now - ESP.LastScan) >= (ESP.ScanInterval or 0.35) then
    pc = ESP.Scan()
    ESP.LastScan = now
  end
  pc = pc or ESP.GetController()
  if not pc then return end
  if (now - (ESP.LastTransform or -999.0)) >= (ESP.TransformInterval or 0.50) then
    ESP.UpdateCanvasTransform(pc)
    ESP.LastTransform = now
  end
  local vw, vh = ESP.Viewport(pc)
  local hyst = CFG.SizeHyst or 2.0
  if math.abs(vw - (ESP.ViewW or 0)) > hyst or math.abs(vh - (ESP.ViewH or 0)) > hyst then
    ESP.ViewW, ESP.ViewH = vw, vh
  else
    vw, vh = ESP.ViewW, ESP.ViewH
  end

  local active = {}
  for _, item in ipairs(ESP.EnemyCache) do
    local c = item.Character
    local key = item.Key
    if ESPValid(c) and ESP.IsAlive(c) then
      local head, feet = ESP.GetHeadFeet(c)
      if head and feet then
        local headS, headPix = ESP.Project(pc, head)
        local feetS, feetPix = ESP.Project(pc, feet)
        if headS and feetS and headPix and feetPix then
          local m = CFG.ScreenMargin or 220
          local on = headPix.X > -m and headPix.X < vw + m
            and headPix.Y > -m and headPix.Y < vh + m
            and feetPix.X > -m and feetPix.X < vw + m
            and feetPix.Y > -m and feetPix.Y < vh + m
          if on then
            local H = feetS.Y - headS.Y
            if H >= (CFG.BoxMinHeight or 14) and H <= vh * 1.5 then
              active[key] = true
              local W = H * (CFG.BoxWidthFactor or 0.62)
              W = math.max(CFG.BoxMinWidth or 22, math.min(CFG.BoxMaxWidth or 320, W))
              local padT = H * (CFG.HeadExtra or 0)
              local padB = H * (CFG.FootExtra or 0)
              local cx = (headS.X + feetS.X) * 0.5
              local L = cx - W * 0.5
              local R = cx + W * 0.5
              local T = headS.Y - padT
              local B = feetS.Y + padB

              local arm = math.min(R - L, B - T) * (CFG.CornerLen or 0.28)
              arm = math.max(CFG.CornerMin or 6, math.min(CFG.CornerMax or 28, arm))
              local th = CFG.CornerThickness or 2.2
              ESP.DrawLine(ESP.EnsureCorner(key, 1, C_WHITE), L, T, L + arm, T, th)
              ESP.DrawLine(ESP.EnsureCorner(key, 2, C_WHITE), L, T, L, T + arm, th)
              ESP.DrawLine(ESP.EnsureCorner(key, 3, C_WHITE), R, T, R - arm, T, th)
              ESP.DrawLine(ESP.EnsureCorner(key, 4, C_WHITE), R, T, R, T + arm, th)
              ESP.DrawLine(ESP.EnsureCorner(key, 5, C_WHITE), L, B, L + arm, B, th)
              ESP.DrawLine(ESP.EnsureCorner(key, 6, C_WHITE), L, B, L, B - arm, th)
              ESP.DrawLine(ESP.EnsureCorner(key, 7, C_WHITE), R, B, R - arm, B, th)
              ESP.DrawLine(ESP.EnsureCorner(key, 8, C_WHITE), R, B, R, B - arm, th)
            else
              ESP.HideTarget(key)
            end
          else
            ESP.HideTarget(key)
          end
        else
          ESP.HideTarget(key)
        end
      else
        ESP.HideTarget(key)
      end
    end
  end
  local seenCache = {}
  for _, it in ipairs(ESP.EnemyCache) do seenCache[it.Key] = true end
  local function stillActive(k) return active[k] == true end
  for k, _ in pairs(ESP.Corners) do
    if not stillActive(k) then ESP.HideTarget(k) end
  end
  for k, _ in pairs(ESP.Corners) do
    if not stillActive(k) and not seenCache[k] then ESP.ReleaseTarget(k) end
  end
end

function ESP.Tick()
  pcall(ESP.Update)
end

function ESP.AttachTimers()
  pcall(function()
    local pc = ESP.GetController()
    if ESPValid(pc) and pc.AddGameTimer then
      if ESP._TimerPC == pc and ESP._TimerHooked then return end
      ESP._TimerPC = pc
      ESP._TimerHooked = true
      pc:AddGameTimer(ESP.LightInterval or 0.033, true, function()
        if ESP.bActive then pcall(ESP.Tick) end
      end)
    else
      pcall(function()
        require("timer").SetGameTimer(1.0, false, function()
          ESP._TimerHooked = false
          ESP.AttachTimers()
        end)
      end)
    end
    pcall(function() require("timer").SetGameTimer(5.0, false, function() ESP.AttachTimers() end) end)
  end)
end

function ESP.Start()
  if ESP.bActive then return end
  ESP.bActive = true
  pcall(ESP.Update)
  ESP.AttachTimers()
end

_G.ESP = ESP

-- ==================== ESP :: esp_clearvision.lua ====================
--[[============================================================
  ESP PACK  |  esp_clearvision.lua
  ESP V2 — CLEAR VISION BR OVERLAY (طبقة رسم فوق الشخصيات)
  مقتلع حرفيًا، مستقل تمامًا (بلا اعتماديات خارجية).
  بيعطي: _G.ClearVisionV2Start / Stop / Sync / Update / Runtime
  بوابته: _G.GTLModConfig.EspV2Enabled
  ============================================================]]--

-- ESP V2 - CLEAR VISION BR OVERLAY (integrated, independently switchable)
-- Source: BRPlayerCharacterBase_ClearVision_BloodRed_Yellow_Highlight
_G.__CLEAR_VISION_V2_INIT_OK, _G.__CLEAR_VISION_V2_INIT_ERROR = pcall(function()
    local FVector2D = _G.FVector2D or import("Vector2D")
    local FLinearColor = _G.FLinearColor or import("LinearColor")

    local SlateBlueprintLibrary = nil
    local WidgetLayoutLibrary = nil
    pcall(function() SlateBlueprintLibrary = import("SlateBlueprintLibrary") end)
    pcall(function() WidgetLayoutLibrary = import("WidgetLayoutLibrary") end)

    local function IsValid(o)
        if not o then return false end
        local ok, value = pcall(function() return slua.isValid(o) end)
        return ok and value == true
    end

    local function V2(x, y)
        if FVector2D then return FVector2D(x, y) end
        return {X=x, Y=y}
    end

    local function Color(r, g, b, a)
        if FLinearColor then return FLinearColor(r, g, b, a or 1.0) end
        return {R=r, G=g, B=b, A=a or 1.0}
    end

    local function CV2Flag(key, defaultValue)
        local cfg = rawget(_G, "GTLModConfig")
        if type(cfg) ~= "table" then return defaultValue == true end
        local v = cfg[key]
        if v == nil then return defaultValue == true end
        return v == true
    end

    local COLORS = {
        Gold        = Color(1.00, 0.84, 0.42, 1.00),
        GoldBright  = Color(1.00, 0.92, 0.62, 1.00),
        GoldSoft    = Color(1.00, 0.90, 0.56, 0.42),
        GoldDim     = Color(0.36, 0.25, 0.055, 0.96),
        Navy        = Color(0.015, 0.10, 0.72, 1.00),
        NavyBright  = Color(0.055, 0.32, 1.00, 1.00),
        NavySoft    = Color(0.16, 0.46, 1.00, 0.38),
        NavyDim     = Color(0.004, 0.018, 0.095, 0.97),
        White       = Color(0.98, 0.98, 0.98, 1.00),
        Dark        = Color(0.025, 0.025, 0.030, 0.94),
        Dark2       = Color(0.045, 0.045, 0.055, 0.97),
        Dark3       = Color(0.015, 0.015, 0.020, 0.98),
        Gray        = Color(0.42, 0.42, 0.42, 1.00),
        Red         = Color(0.86, 0.12, 0.12, 1.00),
        RedBright   = Color(1.00, 0.28, 0.28, 1.00),
        RedSoft     = Color(1.00, 0.28, 0.28, 0.30),
        RedDim      = Color(0.25, 0.02, 0.02, 0.95),
        Green       = Color(0.10, 0.84, 0.26, 1.00),
        GreenBright = Color(0.38, 1.00, 0.50, 1.00),
        GreenSoft   = Color(0.38, 1.00, 0.50, 0.28),
        GreenDim    = Color(0.03, 0.20, 0.05, 0.96),

        -- REAL PLAYER: vivid blood-red metallic/gradient theme.
        BloodRed       = Color(0.84, 0.010, 0.018, 1.00),
        BloodRedBright = Color(1.00, 0.025, 0.040, 1.00),
        BloodRedSoft   = Color(1.00, 0.24, 0.22, 0.46),
        BloodRedDim    = Color(0.26, 0.002, 0.008, 0.98),
        BloodRedShade  = Color(0.10, 0.000, 0.004, 0.66),

        -- BOT: vivid highlighted yellow metallic/gradient theme.
        Yellow         = Color(1.00, 0.76, 0.000, 1.00),
        YellowBright   = Color(1.00, 0.96, 0.10, 1.00),
        YellowSoft     = Color(1.00, 0.88, 0.20, 0.48),
        YellowDim      = Color(0.48, 0.27, 0.000, 0.98),
        YellowShade    = Color(0.16, 0.075, 0.000, 0.66),
        BotRedText     = Color(0.94, 0.010, 0.020, 1.00),
    }

    local ClearVisionV2 = rawget(_G, "__CLEAR_VISION_ESP_V2")
    local CV2_BUILD = "cv-esp-v2-matchfix-r2-033"

    -- Hot-reload safety: stop an older runtime before replacing its table so its
    -- native timers cannot keep firing in parallel with this build.
    if type(ClearVisionV2) == "table" and ClearVisionV2.Build ~= CV2_BUILD
        and type(ClearVisionV2.Stop) == "function" then
        pcall(ClearVisionV2.Stop)
    end

    if type(ClearVisionV2) ~= "table" or ClearVisionV2.Build ~= CV2_BUILD then
        ClearVisionV2 = {
            Build = CV2_BUILD,
            Active = false,
            ESPCanvas = nil,
            Controller = nil,
            LocalPawn = nil,
            EnemyCache = {},
            EnemyWidgets = {},
            MaxEnemies = 20,
            RangeMeters = 250.0,
            ScanInterval = 1.0,
            DrawInterval = 0.0167,
            _CanvasScaleX = 1.0,
            _CanvasScaleY = 1.0,
            _CanvasOffsetX = 0.0,
            _CanvasOffsetY = 0.0,
            _CachedViewportW = 1920,
            _CachedViewportH = 1080,
            _CapsuleCache = setmetatable({}, {__mode="k"}),
            _ProjectionCache = {},
            EnemyMeta = {},
            RealEnemyCount = 0,
            BotEnemyCount = 0,
            Counter = nil,
            _FrameSerial = 0,
            _TransformEveryNFrames = 6,
            _CounterEveryNFrames = 6,
            _TimerGeneration = 0,
        }
        _G.__CLEAR_VISION_ESP_V2 = ClearVisionV2
    else
        -- Ensure hot-loaded builds pick up the requested cadence and optimization defaults.
        ClearVisionV2.DrawInterval = 0.0167
        ClearVisionV2.ScanInterval = ClearVisionV2.ScanInterval or 1.0
        ClearVisionV2._FrameSerial = ClearVisionV2._FrameSerial or 0
        ClearVisionV2._TransformEveryNFrames = ClearVisionV2._TransformEveryNFrames or 6
        ClearVisionV2._CounterEveryNFrames = ClearVisionV2._CounterEveryNFrames or 6
        ClearVisionV2._TimerGeneration = ClearVisionV2._TimerGeneration or 0
    end

    local REF_W = 688.0
    local REF_H = 996.0
    local REF_BODY_TOP = 172.0
    local REF_BODY_BOTTOM = 900.0
    local REF_BODY_SPAN = REF_BODY_BOTTOM - REF_BODY_TOP

    local function SetVisible(widget, visible)
        if not IsValid(widget) then return false end
        local vis = visible and UEnums.ESlateVisibility.SelfHitTestInvisible or UEnums.ESlateVisibility.Collapsed
        local ok = pcall(function() widget:SetWidgetVisibility(vis) end)
        return ok
    end

    local function SetTextColor(widget, linearColor)
        if not IsValid(widget) then return false end
        local ok = pcall(function()
            local FSlateColor = nil
            pcall(function()
                FSlateColor = import("SlateColor") or import("/Script/SlateCore.SlateColor")
            end)
            if FSlateColor then widget:SetColorAndOpacity(FSlateColor(linearColor))
            else widget:SetColorAndOpacity(linearColor) end
        end)
        return ok
    end

    local function SetFontSize(widget, size)
        if not IsValid(widget) then return false end
        local ok = pcall(function()
            if widget.Font then
                local f = widget.Font
                f.Size = math.max(5, math.floor(size + 0.5))
                widget:SetFont(f)
            end
        end)
        return ok
    end

    local function SetFontBold(widget)
        if not IsValid(widget) then return false end
        local ok = pcall(function()
            if widget.Font then
                local f = widget.Font
                pcall(function() f.TypefaceFontName = "Bold" end)
                pcall(function() f.FontName = "Bold" end)
                widget:SetFont(f)
            end
        end)
        return ok
    end

    local function DestroyWidget(widget)
        if not widget then return end
        pcall(function() widget:RemoveFromParent() end)
        pcall(function() widget:ConditionalBeginDestroy() end)
    end

    -- Fresh match/session resolvers. Classic/TDM can replace the world, controller,
    -- pawn and HUD canvas while an old object still reports as valid for a short time.
    -- Never trust the cached controller/pawn as the first source during a transition.
    local function GetWorldSafe()
        local world=nil
        pcall(function()
            if slua and slua.getWorld then world=slua.getWorld() end
        end)
        return world
    end

    local function ResolveControllerFresh()
        local pc=nil
        pcall(function()
            if GameplayData and GameplayData.GetPlayerController then
                pc=GameplayData.GetPlayerController()
            end
        end)
        if not IsValid(pc) then
            pcall(function()
                if slua_GameFrontendHUD and slua_GameFrontendHUD.GetPlayerController then
                    pc=slua_GameFrontendHUD:GetPlayerController()
                end
            end)
        end
        return IsValid(pc) and pc or nil
    end

    local function GetController()
        local fresh=ResolveControllerFresh()
        if IsValid(fresh) then
            if ClearVisionV2.Controller~=fresh then
                ClearVisionV2.Controller=fresh
                ClearVisionV2.LocalPawn=nil
            end
            return fresh
        end
        local cached=ClearVisionV2.Controller
        return IsValid(cached) and cached or nil
    end

    local function ResolveLocalPawnFresh(pc)
        local pawn=nil

        -- BR/TDM source uses GetPlayerCharacter in several match systems; prefer it
        -- when available, then fall back through the other runtime accessors.
        pcall(function()
            if GameplayData and GameplayData.GetPlayerCharacter then
                pawn=GameplayData.GetPlayerCharacter()
            end
        end)
        if not IsValid(pawn) then
            pcall(function()
                if GameplayData and GameplayData.GetLocalCharacter then
                    pawn=GameplayData.GetLocalCharacter()
                end
            end)
        end
        if not IsValid(pawn) and IsValid(pc) then
            pcall(function()
                if pc.GetPlayerCharacterSafety then pawn=pc:GetPlayerCharacterSafety() end
            end)
        end
        if not IsValid(pawn) and IsValid(pc) then
            pcall(function()
                if pc.GetPawn then pawn=pc:GetPawn() end
            end)
        end
        return IsValid(pawn) and pawn or nil
    end

    local function GetLocalPawn(pc)
        local fresh=ResolveLocalPawnFresh(pc)
        if IsValid(fresh) then
            ClearVisionV2.LocalPawn=fresh
            return fresh
        end
        local cached=ClearVisionV2.LocalPawn
        return IsValid(cached) and cached or nil
    end

    local function GetActorLocation(actor)
        if not IsValid(actor) then return nil end
        local loc = nil
        pcall(function()
            if actor.K2_GetActorLocation then loc = actor:K2_GetActorLocation()
            elseif actor.GetActorLocation then loc = actor:GetActorLocation() end
        end)
        if not loc then
            pcall(function()
                if Game and Game.GetActorLocation then loc = Game:GetActorLocation(actor) end
            end)
        end
        return loc
    end

    local function DistanceMeters(a, b)
        if not a or not b then return math.huge end
        local dx = (a.X or 0) - (b.X or 0)
        local dy = (a.Y or 0) - (b.Y or 0)
        local dz = (a.Z or 0) - (b.Z or 0)
        return math.sqrt(dx*dx + dy*dy + dz*dz) / 100.0
    end

    local function GetPlayerState(character)
        if not IsValid(character) then return nil end
        local ps = nil
        pcall(function()
            if character.GetPlayerStateSafety then ps = character:GetPlayerStateSafety() end
        end)
        if not IsValid(ps) then pcall(function()
            if character.GetPlayerState then ps = character:GetPlayerState() end
        end) end
        if not IsValid(ps) then pcall(function() ps = character.PlayerState end) end
        return IsValid(ps) and ps or nil
    end

    local function GetTeamID(character)
        if not IsValid(character) then return nil end
        local team = nil
        pcall(function()
            if character.GetTeamID then team = character:GetTeamID() end
        end)
        if team == nil then
            local ps = GetPlayerState(character)
            if ps then
                pcall(function() if ps.GetTeamID then team = ps:GetTeamID() end end)
                if team == nil then pcall(function() team = ps.TeamID end) end
            end
        end
        if team == nil then pcall(function() team = character.TeamID end) end
        return team
    end

    local function IsAlive(character)
        if not IsValid(character) then return false end

        local ok, alive = pcall(function()
            if type(character.IsAlive) == "function" then return character:IsAlive() end
        end)
        if ok and type(alive) == "boolean" then return alive end

        local hp = nil
        pcall(function()
            if character.Health ~= nil then hp = character.Health
            elseif character.HP ~= nil then hp = character.HP
            elseif character.GetHealth then hp = character:GetHealth() end
        end)
        hp = tonumber(hp)
        return hp ~= nil and hp == hp and hp > 0
    end

    local function GetHealthPercent(character)
        local hp, maxHp = nil, nil
        pcall(function()
            if character.Health ~= nil then hp = character.Health
            elseif character.HP ~= nil then hp = character.HP
            elseif character.GetHealth then hp = character:GetHealth() end

            if character.MaxHealth ~= nil then maxHp = character.MaxHealth
            elseif character.HealthMax ~= nil then maxHp = character.HealthMax
            elseif character.MaxHP ~= nil then maxHp = character.MaxHP
            elseif character.GetHealthMax then maxHp = character:GetHealthMax()
            elseif character.GetMaxHealth then maxHp = character:GetMaxHealth() end
        end)

        hp = tonumber(hp) or 0
        maxHp = tonumber(maxHp) or 100
        if maxHp <= 0 then maxHp = 100 end
        local pct = hp / maxHp
        if pct < 0 then pct = 0 end
        if pct > 1 then pct = 1 end
        return pct
    end

    local function GetPlayerKey(character)
        local key = nil
        pcall(function()
            if character.GetPlayerKey then key = character:GetPlayerKey() end
        end)
        if key == nil then pcall(function() key = character.PlayerKey end) end
        if key == nil then
            local ps = GetPlayerState(character)
            if ps then pcall(function() key = ps.PlayerKey end) end
        end
        return key
    end

    local function Clamp(v, lo, hi)
        if v < lo then return lo end
        if v > hi then return hi end
        return v
    end

    -- Resolve the actual in-game player name. No fixed Clear Vision/Target Vision text.
    local function GetPlayerName(character)
        if not IsValid(character) then return "ENEMY", false end
        local name = nil
        local function accept(value)
            if value == nil or value == false then return end
            local ok, txt = pcall(tostring, value)
            if ok and txt ~= "" and txt ~= "nil" and txt ~= "None" then name = txt end
        end

        pcall(function()
            if type(character.GetPlayerNameSafety) == "function" then accept(character:GetPlayerNameSafety()) end
        end)
        if not name then
            pcall(function()
                if type(character.GetPlayerName) == "function" then accept(character:GetPlayerName()) end
            end)
        end

        if not name then
            local ps = GetPlayerState(character)
            if ps then
                pcall(function()
                    if type(ps.GetPlayerName) == "function" then accept(ps:GetPlayerName()) end
                end)
                if not name then pcall(function() accept(ps.PlayerName) end) end
                if not name then pcall(function() accept(ps.PlayerNamePrivate) end) end
            end
        end

        if name then return name, true end
        return "ENEMY", false
    end

    -- Bot classification follows the same runtime signals used by the supplied example.
    local function IsAI(character)
        if not IsValid(character) then return false end
        local isAI, hasSignal = false, false
        local function accept(v)
            if v == true or v == 1 then isAI, hasSignal = true, true
            elseif v == false or v == 0 then hasSignal = true end
        end
        local function field(obj, k)
            if not obj then return end
            pcall(function() accept(obj[k]) end)
        end
        local function method(obj, k)
            if not obj then return end
            pcall(function()
                local fn = obj[k]
                if type(fn) == "function" then accept(fn(obj)) end
            end)
        end

        pcall(function() if Game and Game.IsAI then accept(Game:IsAI(character)) end end)
        if not isAI then field(character, "bIsAI") end
        if not isAI then field(character, "IsAI") end
        if not isAI then method(character, "IsBot") end

        if not isAI then
            local ps = GetPlayerState(character)
            if ps then
                field(ps, "bIsABot")
                if not isAI then field(ps, "bIsBot") end
                if not isAI then field(ps, "bIsAI") end
                if not isAI then method(ps, "IsBot") end
            end
        end
        return isAI == true
    end

    local function GetViewportSize(pc)
        local w, h = 0, 0
        pcall(function()
            if pc and pc.GetViewportSize then
                local v = V2(0,0)
                pc:GetViewportSize(v)
                if v and type(v.X)=="number" and type(v.Y)=="number" then w,h=v.X,v.Y end
            end
        end)
        if w <= 200 then
            pcall(function()
                if WidgetLayoutLibrary and WidgetLayoutLibrary.GetViewportSize then
                    local v=WidgetLayoutLibrary.GetViewportSize(pc)
                    if v and type(v.X)=="number" and type(v.Y)=="number" then w,h=v.X,v.Y end
                end
            end)
        end
        if w <= 200 then w,h=ClearVisionV2._CachedViewportW or 1920,ClearVisionV2._CachedViewportH or 1080 end
        ClearVisionV2._CachedViewportW,ClearVisionV2._CachedViewportH=w,h
        return w,h
    end

    local function GetCharacterBounds(character)
        if not IsValid(character) then return nil, nil end
        local center, halfHeight = nil, nil

        local capsule = ClearVisionV2._CapsuleCache[character]
        if not IsValid(capsule) then
            capsule = nil
            pcall(function()
                if character.GetCapsuleComponent then capsule = character:GetCapsuleComponent()
                elseif character.CapsuleComponent then capsule = character.CapsuleComponent end
            end)
            if IsValid(capsule) then ClearVisionV2._CapsuleCache[character] = capsule end
        end

        if IsValid(capsule) then
            pcall(function()
                if capsule.K2_GetComponentLocation then center = capsule:K2_GetComponentLocation()
                elseif capsule.GetComponentLocation then center = capsule:GetComponentLocation() end

                if capsule.GetScaledCapsuleHalfHeight then halfHeight = capsule:GetScaledCapsuleHalfHeight()
                elseif capsule.GetUnscaledCapsuleHalfHeight then halfHeight = capsule:GetUnscaledCapsuleHalfHeight()
                elseif capsule.CapsuleHalfHeight then halfHeight = capsule.CapsuleHalfHeight end
            end)
        end

        if not center then center = GetActorLocation(character) end
        if not center then return nil, nil end

        if type(halfHeight) ~= "number" or halfHeight < 10 or halfHeight > 200 then
            halfHeight = 85
            pcall(function()
                if character.bIsCrouched then halfHeight = 60 end
                if character.IsProne and character:IsProne() then halfHeight = 25 end
            end)
        end

        local head = {X=center.X, Y=center.Y, Z=center.Z + halfHeight}
        local feet = {X=center.X, Y=center.Y, Z=center.Z - halfHeight}
        return head, feet
    end

    local function ResolveCanvasFresh()
        local tools=nil
        pcall(function() tools=require("GameLua.Mod.BaseMod.Common.UI.InGameUITools") end)
        if not tools then return nil end

        local ui=nil
        pcall(function()
            if tools.GetMainControlBaseUI then ui=tools.GetMainControlBaseUI() end
        end)
        if not IsValid(ui) then return nil end

        local canvas=nil
        pcall(function()
            if IsValid(ui.CanvasPanel_0) then canvas=ui.CanvasPanel_0 end
        end)
        if not IsValid(canvas) then
            pcall(function()
                if IsValid(ui.CanvasPanel_42) then canvas=ui.CanvasPanel_42 end
            end)
        end
        return IsValid(canvas) and canvas or nil
    end

    function ClearVisionV2.InitCanvas(forceRefresh)
        local old=ClearVisionV2.ESPCanvas
        if IsValid(old) and not forceRefresh then return true end

        local canvas=ResolveCanvasFresh()
        if not IsValid(canvas) then return IsValid(old) end

        -- Start()/session watchdog performs full cleanup before a cross-world canvas
        -- replacement. This local branch remains a defensive fallback for UI rebuilds.
        if canvas~=old then
            for key,data in pairs(ClearVisionV2.EnemyWidgets) do
                if data then
                    if data.Root then DestroyWidget(data.Root) end
                    if data.SnapLine and data.SnapLine.Widget then DestroyWidget(data.SnapLine.Widget) end
                    if data.DistanceText and data.DistanceText.Widget then DestroyWidget(data.DistanceText.Widget) end
                    if data.DistanceTextBack and data.DistanceTextBack.Widget then DestroyWidget(data.DistanceTextBack.Widget) end
                end
                ClearVisionV2.EnemyWidgets[key]=nil
            end
            if ClearVisionV2.Counter and ClearVisionV2.Counter.Root then DestroyWidget(ClearVisionV2.Counter.Root) end
            ClearVisionV2.Counter=nil
            ClearVisionV2._CounterVisible=nil
            ClearVisionV2._ProjectionCache={}
        end

        ClearVisionV2.ESPCanvas=canvas
        return true
    end

    function ClearVisionV2.UpdateCanvasTransform(pc)
        if not IsValid(ClearVisionV2.ESPCanvas) then return end
        local success = false

        pcall(function()
            local sbl = SlateBlueprintLibrary
            if sbl and sbl.AbsoluteToLocal then
                local geometry = ClearVisionV2.ESPCanvas:GetCachedGeometry()
                if geometry then
                    local p0 = sbl.AbsoluteToLocal(geometry, V2(0,0))
                    local p1 = sbl.AbsoluteToLocal(geometry, V2(100,100))
                    if p0 and p1 and type(p0.X)=="number" and type(p0.Y)=="number"
                        and type(p1.X)=="number" and type(p1.Y)=="number"
                        and p1.X ~= p0.X and p1.Y ~= p0.Y then
                        ClearVisionV2._CanvasScaleX = (p1.X-p0.X)/100.0
                        ClearVisionV2._CanvasScaleY = (p1.Y-p0.Y)/100.0
                        ClearVisionV2._CanvasOffsetX = p0.X
                        ClearVisionV2._CanvasOffsetY = p0.Y
                        success = true
                    end
                end
            end
        end)

        if not success then
            local scale = 1.0
            pcall(function()
                if WidgetLayoutLibrary and WidgetLayoutLibrary.GetViewportScale then
                    local candidate = WidgetLayoutLibrary.GetViewportScale(pc)
                    if type(candidate)=="number" and candidate > 0 then scale = candidate end
                end
            end)
            ClearVisionV2._CanvasScaleX = 1.0 / scale
            ClearVisionV2._CanvasScaleY = 1.0 / scale
            ClearVisionV2._CanvasOffsetX = 0
            ClearVisionV2._CanvasOffsetY = 0
        end
    end

    local function ScreenToCanvas(p)
        if not p then return nil end
        return {
            X = p.X * (ClearVisionV2._CanvasScaleX or 1.0) + (ClearVisionV2._CanvasOffsetX or 0.0),
            Y = p.Y * (ClearVisionV2._CanvasScaleY or 1.0) + (ClearVisionV2._CanvasOffsetY or 0.0)
        }
    end

    local function ProjectToCanvas(pc, worldLoc, cache)
        cache = cache or {}
        cache.Pix = cache.Pix or V2(0,0)
        local pix = cache.Pix
        pix.X, pix.Y = 0,0

        local okProjection = false
        pcall(function()
            local result = pc:ProjectWorldLocationToScreen(worldLoc, pix, true)
            okProjection = result == true or result == 1 or (pix.X ~= 0 or pix.Y ~= 0)
        end)
        if not okProjection then return false, nil end
        return true, ScreenToCanvas(pix)
    end

    local function NewWidget(path, outer)
        local obj = nil
        pcall(function() obj = CGame:NewObjectFromPath(path, outer) end)
        return IsValid(obj) and obj or nil
    end

    local function AddChild(parent, child, zOrder)
        if not IsValid(parent) or not IsValid(child) then return nil end
        local slot = nil
        pcall(function()
            slot = parent:AddChildToCanvas(child)
            if slot then
                slot:SetAutoSize(false)
                if zOrder then slot:SetZOrder(zOrder) end
            end
        end)
        return IsValid(slot) and slot or nil
    end

    local function CreateBorder(parent, color, z)
        local widget = NewWidget("/Script/UMG.Border", parent)
        if not widget then return nil end
        pcall(function()
            widget:SetBrushColor(color)
            widget:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible)
            widget:SetRenderTransformPivot(V2(0.0,0.5))
        end)
        local slot = AddChild(parent, widget, z or 1)
        if not slot then DestroyWidget(widget) return nil end
        return {Widget=widget, Slot=slot}
    end

    local function CreateText(parent, value, color, fontSize, z)
        local widget = NewWidget("/Script/UMG.TextBlock", parent)
        if not widget then return nil end
        pcall(function()
            widget:SetText(tostring(value or ""))
            widget:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible)
            if widget.SetJustification then widget:SetJustification(1) end
            if widget.SetAutoWrapText then widget:SetAutoWrapText(false) end
            if widget.SetClipping and UEnums and UEnums.EWidgetClipping and UEnums.EWidgetClipping.ClipToBounds then
                widget:SetClipping(UEnums.EWidgetClipping.ClipToBounds)
            end
        end)
        SetTextColor(widget, color or COLORS.White)
        SetFontSize(widget, fontSize or 12)

        local slot = AddChild(parent, widget, z or 5)
        if not slot then DestroyWidget(widget) return nil end
        return {Widget=widget, Slot=slot}
    end

    local function SetRect(item, x, y, w, h)
        if not item or not IsValid(item.Slot) then return false end
        local ok = pcall(function()
            item.Slot:SetPosition(V2(x,y))
            item.Slot:SetSize(V2(math.max(0.5,w), math.max(0.5,h)))
        end)
        return ok
    end

    local function SetLine(item, x1, y1, x2, y2, thickness)
        if not item or not IsValid(item.Widget) or not IsValid(item.Slot) then return false end
        local dx, dy = x2-x1, y2-y1
        local length = math.sqrt(dx*dx + dy*dy)
        if length < 0.2 then SetVisible(item.Widget, false) return false end

        local angle = ((math.atan2 and math.atan2(dy,dx)) or math.atan(dy,dx)) * 180.0 / math.pi
        local ok = pcall(function()
            item.Slot:SetPosition(V2(x1, y1-thickness*0.5))
            item.Slot:SetSize(V2(length, math.max(0.5,thickness)))
            item.Widget:SetRenderAngle(angle)
            item.Widget:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible)
        end)
        return ok
    end

    local function SetBorderColor(item, color)
        if item and IsValid(item.Widget) then
            pcall(function() item.Widget:SetBrushColor(color) end)
        end
    end

    local function SetTextValue(item, value)
        if item and IsValid(item.Widget) then
            pcall(function() item.Widget:SetText(tostring(value)) end)
        end
    end

    local function ApplyEnemyTheme(data, isAI)
        if not data then return end

        -- BOT = highlighted yellow gradient + blood-red text.
        -- REAL = highlighted blood-red gradient + white text.
        local stroke      = isAI and COLORS.YellowBright or COLORS.BloodRedBright
        local innerStroke = isAI and COLORS.Yellow       or COLORS.BloodRed
        local dim         = isAI and COLORS.YellowDim    or COLORS.BloodRedDim
        local topGlow     = isAI and COLORS.YellowSoft   or COLORS.BloodRedSoft
        local bottomShade = isAI and COLORS.YellowShade  or COLORS.BloodRedShade
        local textColor   = isAI and COLORS.BotRedText   or COLORS.White

        for _,item in ipairs(data.Arc or {}) do SetBorderColor(item, stroke) end
        for _,item in ipairs(data.PlateLines or {}) do SetBorderColor(item, stroke) end
        for _,item in ipairs(data.StatusOuter or {}) do SetBorderColor(item, stroke) end
        for _,item in ipairs(data.PlateCornerFill or {}) do SetBorderColor(item, dim) end

        if data.PlateBGCore then SetBorderColor(data.PlateBGCore, dim) end
        if data.PlateBGMid then SetBorderColor(data.PlateBGMid, innerStroke) end
        if data.PlateTopGlow then SetBorderColor(data.PlateTopGlow, topGlow) end
        if data.PlateBottomShade then SetBorderColor(data.PlateBottomShade, bottomShade) end

        if data.SnapLine then SetBorderColor(data.SnapLine, stroke) end
        if data.TitleText then SetTextColor(data.TitleText.Widget, textColor) end
        if data.DistanceText then SetTextColor(data.DistanceText.Widget, textColor) end
        if data.DistanceTextBack then SetTextColor(data.DistanceTextBack.Widget, textColor) end

        data.LastThemeAI = isAI == true
    end

    local function ApplyV2FeatureVisibility(data)
        if not data then return end

        local showBracket = CV2Flag("EspV2Bracket", true)
        local showName = CV2Flag("EspV2Name", true)
        local showHealth = CV2Flag("EspV2Health", true)

        -- Visibility is a state change, not a frame update. Avoid dozens of UMG
        -- SetWidgetVisibility calls per enemy on every 0.033s draw tick.
        if data._VisBracket ~= showBracket then
            data._VisBracket = showBracket
            for _,item in ipairs(data.Arc or {}) do
                if item and item.Widget then SetVisible(item.Widget, showBracket) end
            end
        end

        if data._VisName ~= showName then
            data._VisName = showName
            local nameItems = {
                data.PlateBGCore, data.PlateBGMid, data.PlateTopGlow, data.PlateBottomShade,
                data.TitleText
            }
            for _,item in ipairs(nameItems) do
                if item and item.Widget then SetVisible(item.Widget, showName) end
            end
            for _,item in ipairs(data.PlateLines or {}) do
                if item and item.Widget then SetVisible(item.Widget, showName) end
            end
            for _,item in ipairs(data.PlateCornerFill or {}) do
                if item and item.Widget then SetVisible(item.Widget, showName) end
            end
        end

        if data._VisHealth ~= showHealth then
            data._VisHealth = showHealth
            for _,item in ipairs(data.StatusOuter or {}) do
                if item and item.Widget then SetVisible(item.Widget, showHealth) end
            end
            for _,item in ipairs(data.StatusInner or {}) do
                if item and item.Widget then SetVisible(item.Widget, showHealth) end
            end
        end
    end

    local function SetRootVisible(data, visible)
        if not data or not data.Root or data._RootVisible == visible then return end
        data._RootVisible = visible
        SetVisible(data.Root, visible)
    end

    local function SetSnapVisible(data, visible)
        if not data or not data.SnapLine or not data.SnapLine.Widget or data._SnapVisible == visible then return end
        data._SnapVisible = visible
        SetVisible(data.SnapLine.Widget, visible)
    end

    local function SetDistanceVisible(data, visible)
        if not data or data._DistanceVisible == visible then return end
        data._DistanceVisible = visible
        if data.DistanceText and data.DistanceText.Widget then SetVisible(data.DistanceText.Widget, visible) end
        if data.DistanceTextBack and data.DistanceTextBack.Widget then SetVisible(data.DistanceTextBack.Widget, visible) end
    end

    local function CreateEnemyWidget(key)
        if not ClearVisionV2.InitCanvas(false) then return nil end
        local parent = ClearVisionV2.ESPCanvas
        if not IsValid(parent) then return nil end

        local root = NewWidget("/Script/UMG.CanvasPanel", parent)
        if not root then return nil end
        local rootSlot = AddChild(parent, root, 20)
        if not rootSlot then DestroyWidget(root) return nil end

        local data = {
            Root=root,
            RootSlot=rootSlot,
            Arc={},
            PlateLines={},
            PlateCornerFill={},
            StatusOuter={},
            StatusInner={},
            Key=key,
            LastScale=nil,
            LastX=nil,
            LastY=nil,
            LastDistance=nil,
            LastHealth=nil,
            LastName=nil,
            LastThemeAI=nil,
            LastDistanceFont=nil,
            LastDistanceRenderedText=nil,
            LastDistanceAppliedFont=nil,
            _RootVisible=nil,
            _SnapVisible=nil,
            _DistanceVisible=nil,
            _VisBracket=nil,
            _VisName=nil,
            _VisHealth=nil,
        }

        -- The name plate fill is split into two contained rectangles. Their union
        -- stays entirely inside the 8-edge chamfered outline and cannot leak outside it.
        data.PlateBGCore = CreateBorder(root, COLORS.Dark2, 4)
        data.PlateBGMid = CreateBorder(root, COLORS.Dark2, 4)
        data.PlateTopGlow = CreateBorder(root, COLORS.GoldSoft, 5)
        data.PlateBottomShade = CreateBorder(root, Color(0.05,0.025,0.0,0.50), 5)
        data.TitleText = CreateText(root, "", COLORS.White, 22, 7)

        -- Distance lives directly on the game canvas. It has no background.
        data.DistanceTextBack = CreateText(parent, "", COLORS.Gold, 20, 58)
        data.DistanceText = CreateText(parent, "", COLORS.Gold, 20, 59)
        SetFontBold(data.DistanceTextBack and data.DistanceTextBack.Widget)
        SetFontBold(data.DistanceText and data.DistanceText.Widget)

        for i=1,8 do data.PlateLines[i] = CreateBorder(root, COLORS.Gold, 6) end
        for i=1,4 do data.PlateCornerFill[i] = CreateBorder(root, COLORS.GoldDim, 4) end
        for i=1,4 do
            data.StatusOuter[i] = CreateBorder(root, COLORS.Gold, 6)
            data.StatusInner[i] = CreateBorder(root, COLORS.Gray, 7)
        end

        -- 14 tapered main-arc segments + 4 mini brackets x 2 segments each.
        for i=1,22 do data.Arc[i] = CreateBorder(root, COLORS.Gold, 2) end

        -- Top-origin ESP line.
        data.SnapLine = CreateBorder(parent, COLORS.Gold, 1)

        if not data.PlateBGCore or not data.PlateBGMid or not data.PlateTopGlow or not data.PlateBottomShade or not data.TitleText or
           not data.DistanceText or not data.DistanceTextBack or not data.SnapLine then
            if data.SnapLine and data.SnapLine.Widget then DestroyWidget(data.SnapLine.Widget) end
            if data.DistanceText and data.DistanceText.Widget then DestroyWidget(data.DistanceText.Widget) end
            if data.DistanceTextBack and data.DistanceTextBack.Widget then DestroyWidget(data.DistanceTextBack.Widget) end
            DestroyWidget(root)
            return nil
        end

        ClearVisionV2.EnemyWidgets[key] = data
        return data
    end

    local function LayoutEnemy(data, s, displayName)
        if not data then return end
        local function X(v) return v*s end
        local function Y(v) return v*s end

        pcall(function() data.RootSlot:SetSize(V2(REF_W*s, REF_H*s)) end)

        -- Main bracket. The lower endpoint is aligned to REF_BODY_BOTTOM, so the
        -- visual bracket begins/ends on the same horizontal level as the enemy soles.
        local arcIndex = 1
        local cx, cy = 343, 550
        local rx, ry = 195.5, 356.0
        local function drawTaperedArc(a0, a1, segments)
            local px,py=nil,nil
            for i=0,segments do
                local t=i/segments
                local a=a0+(a1-a0)*t
                local xx=cx+math.cos(a)*rx
                local yy=cy+math.sin(a)*ry
                if px then
                    local mid=(i-0.5)/segments
                    local bell=math.sin(math.pi*mid)
                    if bell<0 then bell=0 end
                    local thin=Clamp(2.4*s,1.0,1.8)
                    local thick=Clamp(12.5*s,3.0,6.0)
                    local thickness=thin+(thick-thin)*(bell^1.45)
                    SetLine(data.Arc[arcIndex],X(px),Y(py),X(xx),Y(yy),thickness)
                    arcIndex=arcIndex+1
                end
                px,py=xx,yy
            end
        end
        drawTaperedArc(math.pi*0.56,math.pi*1.44,7)
        drawTaperedArc(-math.pi*0.44,math.pi*0.44,7)

        -- Four small brackets: two per side, placed INSIDE the main bracket and
        -- sampled from a smaller parallel ellipse so they stay parallel to it.
        local innerRX,innerRY=166.0,296.0
        local function miniBracket(centerA, slot)
            local d=math.pi*0.030
            local p={}
            for j=-1,1 do
                local a=centerA+j*d
                p[#p+1]={cx+math.cos(a)*innerRX,cy+math.sin(a)*innerRY}
            end
            local t=Clamp(7.0*s,1.6,3.8)
            SetLine(data.Arc[slot],X(p[1][1]),Y(p[1][2]),X(p[2][1]),Y(p[2][2]),t)
            SetLine(data.Arc[slot+1],X(p[2][1]),Y(p[2][2]),X(p[3][1]),Y(p[3][2]),t)
        end
        miniBracket(math.pi*0.84,15)
        miniBracket(math.pi*1.16,17)
        miniBracket(-math.pi*0.16,19)
        miniBracket(math.pi*0.16,21)

        -- Name + health are always above the head. Minimum pixel sizes keep them
        -- readable at long range without moving down onto the player body.
        displayName=tostring(displayName or "ENEMY")
        local nameLen=#displayName
        pcall(function() if utf8 and utf8.len then nameLen=utf8.len(displayName) or nameLen end end)
        if nameLen < 1 then nameLen=1 end

        local maxPlateW=420.0
        local minPlateW=118.0
        local padding=24.0
        local nameFont=Clamp(58*s,13,44)
        local estimated=nameLen*nameFont*0.60
        if estimated+padding>maxPlateW then
            nameFont=math.max(9.0,(maxPlateW-padding)/(nameLen*0.60))
            estimated=nameLen*nameFont*0.60
        end
        local plateW=Clamp(estimated+padding,minPlateW,maxPlateW)
        local plateH=Clamp(nameFont*1.50,28,64)

        local q=Clamp(28*s,7,21)
        local gap=Clamp(8*s,3,8)
        local statusW=q*4+gap*3
        local headLocalY=REF_BODY_TOP*s
        local bodyGap=Clamp(18*s,8,18)
        local statusGap=Clamp(7*s,3,8)
        local statusY=headLocalY-bodyGap-q
        local plateY=statusY-statusGap-plateH
        local plateCX=X(343)
        local plateX=plateCX-plateW*0.5

        -- True chamfered rectangle / elongated octagon: 8 distinct edges.
        local cut=Clamp(plateH*0.24,6,16)
        local pts={
            {plateX+cut,plateY},
            {plateX+plateW-cut,plateY},
            {plateX+plateW,plateY+cut},
            {plateX+plateW,plateY+plateH-cut},
            {plateX+plateW-cut,plateY+plateH},
            {plateX+cut,plateY+plateH},
            {plateX,plateY+plateH-cut},
            {plateX,plateY+cut},
        }

        -- Contained background: no rectangle extends beyond the octagon.
        SetRect(data.PlateBGCore,plateX+cut,plateY,math.max(1,plateW-cut*2),plateH)
        SetRect(data.PlateBGMid,plateX,plateY+cut,plateW,math.max(1,plateH-cut*2))
        local bandInset=math.max(2.0,cut*0.60)
        local bandW=math.max(1,plateW-bandInset*2)
        local bandH=math.max(1,plateH*0.18)
        SetRect(data.PlateTopGlow,plateX+bandInset,plateY+plateH*0.12,bandW,bandH)
        SetRect(data.PlateBottomShade,plateX+bandInset,plateY+plateH*0.70,bandW,bandH)

        -- Fill the four beveled corner wedges so no background gaps remain.
        local fillT=math.max(1.0,cut*1.22)
        SetLine(data.PlateCornerFill[1],plateX,plateY+cut,plateX+cut,plateY,fillT)
        SetLine(data.PlateCornerFill[2],plateX+plateW-cut,plateY,plateX+plateW,plateY+cut,fillT)
        SetLine(data.PlateCornerFill[3],plateX+plateW,plateY+plateH-cut,plateX+plateW-cut,plateY+plateH,fillT)
        SetLine(data.PlateCornerFill[4],plateX+cut,plateY+plateH,plateX,plateY+plateH-cut,fillT)

        local textPad=math.max(6.0,cut*0.60)
        SetRect(data.TitleText,plateX+textPad,plateY+2,plateW-textPad*2,plateH-4)
        SetFontSize(data.TitleText.Widget,nameFont)

        for i=1,8 do
            local a=pts[i]
            local b=pts[(i%8)+1]
            SetLine(data.PlateLines[i],a[1],a[2],b[1],b[2],Clamp(3.1*s,1.2,2.8))
        end

        local statusX=plateCX-statusW*0.5
        for i=1,4 do
            local bx=statusX+(i-1)*(q+gap)
            SetRect(data.StatusOuter[i],bx,statusY,q,q)
            local inset=math.max(2,q*0.14)
            SetRect(data.StatusInner[i],bx+inset,statusY+inset,q-inset*2,q-inset*2)
        end

        data.LastScale=s

        -- Geometry rebuilds call SetLine(), which makes line widgets visible.
        -- Mark feature visibility as dirty so OFF toggles are re-applied on
        -- this same draw tick. This fixes PLAYER NAME leaving its box/border
        -- visible after the text itself was switched off, and also hardens
        -- BRACKET / HEALTH visibility against future layout refreshes.
        data._VisName=nil
        data._VisBracket=nil
        data._VisHealth=nil
    end

    local function UpdateHealthSegments(data, pct, isAI)
        if not data then return end
        local themeColor=isAI and COLORS.YellowBright or COLORS.BloodRedBright
        local progress=math.max(0,math.min(1,pct or 0))*4.0
        for i=1,4 do
            local c
            if progress>=i then c=themeColor
            elseif progress>(i-1) then c=COLORS.White
            else c=COLORS.Gray end
            SetBorderColor(data.StatusInner[i],c)
        end
    end

    function ClearVisionV2.RemoveEnemy(key)
        local data = ClearVisionV2.EnemyWidgets[key]
        if data then
            if data.Root then DestroyWidget(data.Root) end
            if data.SnapLine and data.SnapLine.Widget then DestroyWidget(data.SnapLine.Widget) end
            if data.DistanceText and data.DistanceText.Widget then DestroyWidget(data.DistanceText.Widget) end
            if data.DistanceTextBack and data.DistanceTextBack.Widget then DestroyWidget(data.DistanceTextBack.Widget) end
        end
        ClearVisionV2.EnemyWidgets[key]=nil
        ClearVisionV2.EnemyCache[key]=nil
        ClearVisionV2.EnemyMeta[key]=nil
        ClearVisionV2._ProjectionCache[key]=nil
    end

    local function CreateCounterOverlay()
        if ClearVisionV2.Counter and IsValid(ClearVisionV2.Counter.Root) then return ClearVisionV2.Counter end
        if not ClearVisionV2.InitCanvas(false) then return nil end
        local parent=ClearVisionV2.ESPCanvas
        if not IsValid(parent) then return nil end

        local root=NewWidget("/Script/UMG.CanvasPanel",parent)
        if not root then return nil end
        local slot=AddChild(parent,root,60)
        if not slot then DestroyWidget(root) return nil end

        local c={
            Root=root,Slot=slot,
            LeftOuter={},RightOuter={},LeftInner={},RightInner={},LeftCornerFill={},RightCornerFill={},Diamond={},DiamondInner={},
            Crown={},Helmet={},
        }

        -- Contained backgrounds for each chamfered half; no rectangular fill can
        -- extend outside the outline.
        c.LeftCore=CreateBorder(root,COLORS.BloodRedDim,0)
        c.LeftMid=CreateBorder(root,COLORS.BloodRed,0)
        c.RightCore=CreateBorder(root,COLORS.YellowDim,0)
        c.RightMid=CreateBorder(root,COLORS.Yellow,0)

        -- Low-alpha highlight bands create a gradient-like metallic depth while
        -- staying within the safe central region of the chamfered panels.
        c.LeftTopGlow=CreateBorder(root,COLORS.BloodRedSoft,1)
        c.LeftBottomShade=CreateBorder(root,COLORS.BloodRedShade,1)
        c.RightTopGlow=CreateBorder(root,COLORS.YellowSoft,1)
        c.RightBottomShade=CreateBorder(root,COLORS.YellowShade,1)

        -- Center red/green diamond uses layered fills for a pseudo-3D gradient look.
        c.CenterRedCore=CreateBorder(root,COLORS.RedDim,1)
        c.CenterRedGlow=CreateBorder(root,COLORS.RedSoft,2)
        c.CenterGreenCore=CreateBorder(root,COLORS.GreenDim,3)
        c.CenterGreenGlow=CreateBorder(root,COLORS.GreenSoft,4)

        c.PlayerText=CreateText(root,"PLAYER: 0",COLORS.White,20,8)
        c.BotText=CreateText(root,"BOT: 0",COLORS.BotRedText,20,8)

        for i=1,8 do c.LeftOuter[i]=CreateBorder(root,COLORS.BloodRedBright,4) end
        for i=1,8 do c.RightOuter[i]=CreateBorder(root,COLORS.YellowBright,4) end
        for i=1,8 do c.LeftInner[i]=CreateBorder(root,COLORS.BloodRed,3) end
        for i=1,8 do c.RightInner[i]=CreateBorder(root,COLORS.Yellow,3) end
        for i=1,4 do c.LeftCornerFill[i]=CreateBorder(root,COLORS.BloodRedDim,1) end
        for i=1,4 do c.RightCornerFill[i]=CreateBorder(root,COLORS.YellowDim,1) end
        for i=1,4 do c.Diamond[i]=CreateBorder(root,COLORS.RedBright,6) end
        for i=1,4 do c.DiamondInner[i]=CreateBorder(root,COLORS.GreenBright,7) end

        -- Crown and helmet are line-art logos so they do not depend on font glyphs.
        for i=1,7 do c.Crown[i]=CreateBorder(root,COLORS.BloodRedBright,7) end
        for i=1,9 do c.Helmet[i]=CreateBorder(root,COLORS.YellowBright,7) end
        c.LeftDivider=CreateBorder(root,COLORS.BloodRedBright,5)
        c.RightDivider=CreateBorder(root,COLORS.YellowBright,5)
        c.StarH=CreateBorder(root,COLORS.GoldBright,7)
        c.StarV=CreateBorder(root,COLORS.GoldBright,7)

        if not c.LeftCore or not c.LeftMid or not c.RightCore or not c.RightMid or
           not c.CenterRedCore or not c.CenterGreenCore or
           not c.PlayerText or not c.BotText or not c.StarH or not c.StarV then
            DestroyWidget(root)
            return nil
        end
        ClearVisionV2.Counter=c
        return c
    end

    local function UpdateCounterOverlay(pc)
        local c=CreateCounterOverlay()
        if not c then return end
        local viewW,viewH=GetViewportSize(pc)

        -- V4 is exactly 20% smaller than V3's 0.31 viewport-width target.
        local screenW=Clamp(viewW*0.248,208,420)
        local screenH=Clamp(screenW*0.105,24,42)
        local top=Clamp(viewH*0.026,10,30)
        local topLeft=ScreenToCanvas({X=(viewW-screenW)*0.5,Y=top})
        local bottomRight=ScreenToCanvas({X=(viewW+screenW)*0.5,Y=top+screenH})
        local w=bottomRight.X-topLeft.X
        local h=bottomRight.Y-topLeft.Y
        if w<=0 or h<=0 then return end

        pcall(function()
            c.Slot:SetPosition(V2(topLeft.X,topLeft.Y))
            c.Slot:SetSize(V2(w,h))
        end)

        local half=w*0.5
        local centerGap=Clamp(h*0.76,14,30)
        local leftX0,leftX1=0,half-centerGap*0.5
        local rightX0,rightX1=half+centerGap*0.5,w
        local bevel=Clamp(h*0.22,5,10)
        local thick=Clamp(h*0.045,1.0,2.2)

        local function octagon(x0,x1,y0,y1,b)
            return {
                {x0+b,y0},{x1-b,y0},{x1,y0+b},{x1,y1-b},
                {x1-b,y1},{x0+b,y1},{x0,y1-b},{x0,y0+b},
            }
        end
        local function drawLoop(lines,pts,t)
            for i=1,8 do
                local a,b=pts[i],pts[(i%8)+1]
                SetLine(lines[i],a[1],a[2],b[1],b[2],t)
            end
        end

        local leftPts=octagon(leftX0,leftX1,0,h,bevel)
        local rightPts=octagon(rightX0,rightX1,0,h,bevel)
        drawLoop(c.LeftOuter,leftPts,thick)
        drawLoop(c.RightOuter,rightPts,thick)

        local inset=Clamp(h*0.105,2.2,4.6)
        local leftInner=octagon(leftX0+inset,leftX1-inset,inset,h-inset,math.max(2,bevel-inset*0.35))
        local rightInner=octagon(rightX0+inset,rightX1-inset,inset,h-inset,math.max(2,bevel-inset*0.35))
        drawLoop(c.LeftInner,leftInner,math.max(0.8,thick*0.62))
        drawLoop(c.RightInner,rightInner,math.max(0.8,thick*0.62))

        -- Backgrounds are unions of two contained rectangles, exactly like the name plate.
        SetRect(c.LeftCore,leftX0+bevel,0,math.max(1,(leftX1-leftX0)-bevel*2),h)
        SetRect(c.LeftMid,leftX0,bevel,math.max(1,leftX1-leftX0),math.max(1,h-bevel*2))
        SetRect(c.RightCore,rightX0+bevel,0,math.max(1,(rightX1-rightX0)-bevel*2),h)
        SetRect(c.RightMid,rightX0,bevel,math.max(1,rightX1-rightX0),math.max(1,h-bevel*2))

        -- Fill the beveled corner wedges so there are no empty gaps in the panel backgrounds.
        local fillT=math.max(1.0,bevel*1.28)
        SetLine(c.LeftCornerFill[1],leftX0,bevel,leftX0+bevel,0,fillT)
        SetLine(c.LeftCornerFill[2],leftX1-bevel,0,leftX1,bevel,fillT)
        SetLine(c.LeftCornerFill[3],leftX1,h-bevel,leftX1-bevel,h,fillT)
        SetLine(c.LeftCornerFill[4],leftX0+bevel,h,leftX0,h-bevel,fillT)
        SetLine(c.RightCornerFill[1],rightX0,bevel,rightX0+bevel,0,fillT)
        SetLine(c.RightCornerFill[2],rightX1-bevel,0,rightX1,bevel,fillT)
        SetLine(c.RightCornerFill[3],rightX1,h-bevel,rightX1-bevel,h,fillT)
        SetLine(c.RightCornerFill[4],rightX0+bevel,h,rightX0,h-bevel,fillT)

        local glowXPad=bevel+inset
        local bandH=math.max(1,h*0.18)
        SetRect(c.LeftTopGlow,leftX0+glowXPad,h*0.10,math.max(1,(leftX1-leftX0)-glowXPad*2),bandH)
        SetRect(c.LeftBottomShade,leftX0+glowXPad,h*0.71,math.max(1,(leftX1-leftX0)-glowXPad*2),bandH)
        SetRect(c.RightTopGlow,rightX0+glowXPad,h*0.10,math.max(1,(rightX1-rightX0)-glowXPad*2),bandH)
        SetRect(c.RightBottomShade,rightX0+glowXPad,h*0.71,math.max(1,(rightX1-rightX0)-glowXPad*2),bandH)

        -- Center red outer quadrilateral + inner green quadrilateral with 3D-like layered fills.
        local cx,cy=half,h*0.5
        local diamondR=h*0.60
        local innerR=diamondR*0.58
        local d={{cx,cy-diamondR},{cx+diamondR,cy},{cx,cy+diamondR},{cx-diamondR,cy}}
        local di={{cx,cy-innerR},{cx+innerR,cy},{cx,cy+innerR},{cx-innerR,cy}}
        for i=1,4 do SetLine(c.Diamond[i],d[i][1],d[i][2],d[(i%4)+1][1],d[(i%4)+1][2],math.max(thick,1.1)) end
        for i=1,4 do SetLine(c.DiamondInner[i],di[i][1],di[i][2],di[(i%4)+1][1],di[(i%4)+1][2],math.max(thick*0.78,1.0)) end

        -- Constrained fills / highlights to fake a metallic 3D gradient inside the diamonds.
        SetRect(c.CenterRedCore,cx-diamondR*0.38,cy-diamondR*0.68,diamondR*0.76,diamondR*1.36)
        SetRect(c.CenterRedGlow,cx-diamondR*0.26,cy-diamondR*0.50,diamondR*0.52,diamondR*0.38)
        SetRect(c.CenterGreenCore,cx-innerR*0.34,cy-innerR*0.62,innerR*0.68,innerR*1.24)
        SetRect(c.CenterGreenGlow,cx-innerR*0.20,cy-innerR*0.40,innerR*0.40,innerR*0.28)

        SetBorderColor(c.CenterRedCore,COLORS.RedDim)
        SetBorderColor(c.CenterRedGlow,COLORS.RedSoft)
        SetBorderColor(c.CenterGreenCore,COLORS.GreenDim)
        SetBorderColor(c.CenterGreenGlow,COLORS.GreenSoft)
        SetLine(c.StarH,cx-h*0.10,cy,cx+h*0.10,cy,math.max(1.0,thick*0.80))
        SetLine(c.StarV,cx,cy-h*0.14,cx,cy+h*0.14,math.max(1.0,thick*0.80))
        if c.StarH then SetVisible(c.StarH.Widget,false) end
        if c.StarV then SetVisible(c.StarV.Widget,false) end

        -- Stylized crown logo on the player side.
        local lcx=leftX0+(leftX1-leftX0)*0.14
        local ly=cy
        local rw=h*0.23
        local rh=h*0.24
        local crownPts={
            {lcx-rw,ly+rh*0.55},{lcx-rw*0.72,ly-rh*0.55},{lcx-rw*0.18,ly+rh*0.02},
            {lcx,ly-rh*0.78},{lcx+rw*0.20,ly+rh*0.02},{lcx+rw*0.72,ly-rh*0.55},{lcx+rw,ly+rh*0.55}
        }
        for i=1,6 do SetLine(c.Crown[i],crownPts[i][1],crownPts[i][2],crownPts[i+1][1],crownPts[i+1][2],math.max(1,thick*1.05)) end
        SetLine(c.Crown[7],lcx-rw,ly+rh*0.70,lcx+rw,ly+rh*0.70,math.max(1,thick*1.05))

        -- Stylized helmet logo on the bot side.
        local rcx=rightX1-(rightX1-rightX0)*0.14
        local topY=ly-rh*0.75
        local botY=ly+rh*0.75
        local hw=rw*0.92
        local hp={
            {rcx-hw,ly-rh*0.40},{rcx-hw*0.62,topY},{rcx,topY-rh*0.10},{rcx+hw*0.62,topY},
            {rcx+hw,ly-rh*0.40},{rcx+hw*0.76,botY},{rcx+hw*0.18,ly+rh*0.28},
            {rcx,botY},{rcx-hw*0.18,ly+rh*0.28},{rcx-hw*0.76,botY}
        }
        for i=1,9 do SetLine(c.Helmet[i],hp[i][1],hp[i][2],hp[i+1][1],hp[i+1][2],math.max(1,thick*1.0)) end

        -- Vertical separators between logo and text.
        local leftDivX=leftX0+(leftX1-leftX0)*0.25
        local rightDivX=rightX1-(rightX1-rightX0)*0.25
        SetLine(c.LeftDivider,leftDivX,h*0.20,leftDivX,h*0.80,math.max(1,thick*0.85))
        SetLine(c.RightDivider,rightDivX,h*0.20,rightDivX,h*0.80,math.max(1,thick*0.85))

        local font=Clamp(h*0.42,10,19)
        SetRect(c.PlayerText,leftDivX+h*0.12,h*0.12,(leftX1-leftDivX)-h*0.20,h*0.76)
        SetRect(c.BotText,rightX0+h*0.12,h*0.12,(rightDivX-rightX0)-h*0.20,h*0.76)
        SetFontSize(c.PlayerText.Widget,font)
        SetFontSize(c.BotText.Widget,font)
        SetFontBold(c.PlayerText.Widget)
        SetFontBold(c.BotText.Widget)
        SetTextColor(c.PlayerText.Widget,COLORS.White)
        SetTextColor(c.BotText.Widget,COLORS.BotRedText)
        SetTextValue(c.PlayerText,"PLAYER: "..tostring(ClearVisionV2.RealEnemyCount or 0))
        SetTextValue(c.BotText,"BOT: "..tostring(ClearVisionV2.BotEnemyCount or 0))
    end

    local function AppendPawnCollection(out, seen, collection)
        if collection==nil then return end
        local addedByArray=false
        pcall(function()
            if type(collection.Num)=="function" and type(collection.Get)=="function" then
                local n=tonumber(collection:Num()) or 0
                for i=0,n-1 do
                    local pawn=collection:Get(i)
                    if IsValid(pawn) and not seen[pawn] then
                        seen[pawn]=true
                        out[#out+1]=pawn
                    end
                end
                addedByArray=true
            end
        end)
        if addedByArray then return end
        pcall(function()
            for _,pawn in pairs(collection) do
                if IsValid(pawn) and not seen[pawn] then
                    seen[pawn]=true
                    out[#out+1]=pawn
                end
            end
        end)
    end

    local function CollectPlayerPawns()
        local out,seen={},{}

        -- Engine snapshot: works in many BR/training builds.
        pcall(function()
            if Game and Game.GetAllPlayerPawns then
                AppendPawnCollection(out,seen,Game:GetAllPlayerPawns())
            end
        end)

        -- GameplayData snapshot: important fallback for Classic/TDM where the engine
        -- pawn list may be unavailable or incomplete during/after match transitions.
        pcall(function()
            if GameplayData and GameplayData.GetAllPlayerCharacters then
                AppendPawnCollection(out,seen,GameplayData.GetAllPlayerCharacters())
            end
        end)
        pcall(function()
            if GameplayData and GameplayData.GameCharacters then
                AppendPawnCollection(out,seen,GameplayData.GameCharacters)
            end
        end)

        return out
    end

    function ClearVisionV2.RefreshEnemies()
        if not ClearVisionV2.Active then return false end

        local pc = GetController()
        local me = GetLocalPawn(pc)
        if not IsValid(pc) or not IsValid(me) then return false end

        local myTeam = GetTeamID(me)
        local myLoc = GetActorLocation(me)
        if not myLoc then return false end

        local pawns=CollectPlayerPawns()
        if type(pawns)~="table" then return false end

        local candidates = {}
        local seen = {}

        pcall(function()
            for _,pawn in pairs(pawns) do
                if IsValid(pawn) and pawn ~= me and IsAlive(pawn) then
                    local team=GetTeamID(pawn)
                    local sameTeam=false
                    if myTeam~=nil and team~=nil then
                        local myNum,teamNum=tonumber(myTeam),tonumber(team)
                        -- Zero/negative IDs are commonly transitional/unknown values.
                        if myNum and teamNum then
                            sameTeam=(myNum>0 and teamNum>0 and myNum==teamNum)
                        else
                            sameTeam=(tostring(myTeam)~="" and tostring(team)~="" and tostring(team)==tostring(myTeam))
                        end
                    end
                    if not sameTeam then
                        local loc = GetActorLocation(pawn)
                        local d = DistanceMeters(myLoc,loc)
                        if d <= ClearVisionV2.RangeMeters then
                            local key = tostring(GetPlayerKey(pawn) or pawn)
                            if not seen[key] then
                                seen[key]=true
                                local name,resolved=GetPlayerName(pawn)
                                local bot=IsAI(pawn)
                                candidates[#candidates+1]={Key=key,Pawn=pawn,Distance=d,Name=name,NameResolved=resolved,IsAI=bot}
                            end
                        end
                    end
                end
            end
        end)

        table.sort(candidates,function(a,b) return a.Distance < b.Distance end)

        local selected, meta = {}, {}
        local realCount, botCount = 0,0
        local count = math.min(#candidates,ClearVisionV2.MaxEnemies)
        for i=1,count do
            local c=candidates[i]
            selected[c.Key]=c.Pawn
            meta[c.Key]={Name=c.Name,NameResolved=c.NameResolved,IsAI=c.IsAI}
            if c.IsAI then botCount=botCount+1 else realCount=realCount+1 end
        end

        local stale={}
        for key in pairs(ClearVisionV2.EnemyCache) do
            if selected[key]==nil or selected[key]~=ClearVisionV2.EnemyCache[key] then stale[#stale+1]=key end
        end
        for _,key in ipairs(stale) do ClearVisionV2.RemoveEnemy(key) end

        local countChanged=(ClearVisionV2.RealEnemyCount~=realCount) or (ClearVisionV2.BotEnemyCount~=botCount)
        ClearVisionV2.EnemyCache=selected
        ClearVisionV2.EnemyMeta=meta
        ClearVisionV2.RealEnemyCount=realCount
        ClearVisionV2.BotEnemyCount=botCount
        if CV2Flag("EspV2Counter", true) and (countChanged or not ClearVisionV2.Counter) then
            UpdateCounterOverlay(pc)
        end
        return true
    end

    local function GetCameraContext(pc)
        if not IsValid(pc) then return nil,nil end
        local camLoc,camYaw=nil,nil
        local mgr=nil
        pcall(function()
            if pc.GetPlayerCameraManager then mgr=pc:GetPlayerCameraManager() end
            if not IsValid(mgr) then mgr=pc.PlayerCameraManager end
        end)
        if IsValid(mgr) then
            pcall(function() if mgr.GetCameraLocation then camLoc=mgr:GetCameraLocation() end end)
            pcall(function()
                if mgr.GetCameraRotation then
                    local r=mgr:GetCameraRotation()
                    if r and r.Yaw~=nil then camYaw=math.rad(r.Yaw) end
                end
            end)
        end
        if camYaw==nil then
            pcall(function()
                if pc.GetControlRotation then
                    local r=pc:GetControlRotation()
                    if r and r.Yaw~=nil then camYaw=math.rad(r.Yaw) end
                end
            end)
        end
        if not camLoc then
            local pawn=GetLocalPawn(pc)
            camLoc=GetActorLocation(pawn)
        end
        return camLoc,camYaw
    end

    local function CanvasBounds(viewW,viewH)
        local a=ScreenToCanvas({X=0,Y=0})
        local b=ScreenToCanvas({X=viewW,Y=viewH})
        return math.min(a.X,b.X),math.max(a.X,b.X),math.min(a.Y,b.Y),math.max(a.Y,b.Y)
    end

    local function IsCanvasOnScreen(p,viewW,viewH,margin,bounds)
        if not p then return false end
        margin=margin or 2
        local minX,maxX,minY,maxY
        if bounds then
            minX,maxX,minY,maxY=bounds[1],bounds[2],bounds[3],bounds[4]
        else
            minX,maxX,minY,maxY=CanvasBounds(viewW,viewH)
        end
        return p.X>=minX+margin and p.X<=maxX-margin and p.Y>=minY+margin and p.Y<=maxY-margin
    end

    local function Get360Angle(pc,worldLoc,centerCanvas,camLoc,camYaw)
        if not worldLoc or not centerCanvas then return nil end
        local pix=V2(0,0)
        local projected=false
        pcall(function()
            local res=pc:ProjectWorldLocationToScreen(worldLoc,pix,true)
            projected=(res==true or res==1)
        end)
        if projected then
            local cp=ScreenToCanvas(pix)
            local dx,dy=cp.X-centerCanvas.X,cp.Y-centerCanvas.Y
            if math.abs(dx)>0.05 or math.abs(dy)>0.05 then
                return (math.atan2 and math.atan2(dy,dx)) or math.atan(dy,dx)
            end
        end
        if not camLoc or camYaw==nil then camLoc,camYaw=GetCameraContext(pc) end
        if not camLoc or camYaw==nil then return nil end
        local dx=(worldLoc.X or 0)-(camLoc.X or 0)
        local dy=(worldLoc.Y or 0)-(camLoc.Y or 0)
        local cy,sy=math.cos(camYaw),math.sin(camYaw)
        local forward=dx*cy+dy*sy
        local right=-dx*sy+dy*cy
        if math.abs(forward)<0.001 and math.abs(right)<0.001 then return nil end
        return (math.atan2 and math.atan2(-forward,right)) or math.atan(-forward,right)
    end

    local function GetEdgePosition(angle,centerCanvas,viewW,viewH,margin,bounds)
        if angle==nil then return nil end
        local minX,maxX,minY,maxY
        if bounds then
            minX,maxX,minY,maxY=bounds[1],bounds[2],bounds[3],bounds[4]
        else
            minX,maxX,minY,maxY=CanvasBounds(viewW,viewH)
        end
        margin=margin or 42
        local halfW=math.max(8,math.min(centerCanvas.X-minX,maxX-centerCanvas.X)-margin)
        local halfH=math.max(8,math.min(centerCanvas.Y-minY,maxY-centerCanvas.Y)-margin)
        local dx,dy=math.cos(angle),math.sin(angle)
        local ax,ay=math.abs(dx),math.abs(dy)
        local tx=ax>0.0001 and halfW/ax or 1e9
        local ty=ay>0.0001 and halfH/ay or 1e9
        local t=math.min(tx,ty)
        return {X=centerCanvas.X+dx*t,Y=centerCanvas.Y+dy*t}
    end

    local function PlaceDistanceText(data,text,font,x,y,color)
        if not data or not data.DistanceText or not data.DistanceTextBack then return end
        text=tostring(text or "--m")
        font=Clamp(font or 18,13,42)
        local width=Clamp(#text*font*0.72+12,46,180)
        local height=Clamp(font*1.35,24,58)
        local drawX=x-width*0.5
        local drawY=y-height*0.5

        -- Position must move every frame, but font/text/color are mostly static.
        SetRect(data.DistanceTextBack,drawX+1.0,drawY+1.0,width,height)
        SetRect(data.DistanceText,drawX,drawY,width,height)

        if not data.LastDistanceAppliedFont or math.abs(data.LastDistanceAppliedFont-font) > 0.49 then
            SetFontSize(data.DistanceTextBack.Widget,font)
            SetFontSize(data.DistanceText.Widget,font)
            data.LastDistanceAppliedFont=font
        end
        if data.LastDistanceRenderedText ~= text then
            SetTextValue(data.DistanceTextBack,text)
            SetTextValue(data.DistanceText,text)
            data.LastDistanceRenderedText=text
        end
        -- Theme changes already recolor distance text in ApplyEnemyTheme.
        SetDistanceVisible(data,true)
    end

    function ClearVisionV2.Update()
        if not CV2Flag("EspV2Enabled", false) then
            if ClearVisionV2.Active then ClearVisionV2.Stop() end
            return false
        end
        if not ClearVisionV2.Active then return false end
        if not ClearVisionV2.InitCanvas(false) then return false end

        local pc=GetController()
        local me=GetLocalPawn(pc)
        if not IsValid(pc) or not IsValid(me) then return false end

        ClearVisionV2._FrameSerial=(ClearVisionV2._FrameSerial or 0)+1
        local frameSerial=ClearVisionV2._FrameSerial

        -- Canvas transform and static counter geometry do not need a 30 FPS refresh.
        -- Throttling these UMG-heavy operations preserves smooth enemy movement.
        if frameSerial == 1 or (frameSerial % (ClearVisionV2._TransformEveryNFrames or 6)) == 0 then
            ClearVisionV2.UpdateCanvasTransform(pc)
        end
        if CV2Flag("EspV2Counter", true) then
            if not (ClearVisionV2.Counter and IsValid(ClearVisionV2.Counter.Root))
                or (frameSerial % (ClearVisionV2._CounterEveryNFrames or 6)) == 0 then
                UpdateCounterOverlay(pc)
            end
            if ClearVisionV2.Counter and ClearVisionV2.Counter.Root and ClearVisionV2._CounterVisible ~= true then
                SetVisible(ClearVisionV2.Counter.Root,true)
                ClearVisionV2._CounterVisible=true
            end
        elseif ClearVisionV2.Counter and ClearVisionV2.Counter.Root and ClearVisionV2._CounterVisible ~= false then
            SetVisible(ClearVisionV2.Counter.Root,false)
            ClearVisionV2._CounterVisible=false
        end
        local myLoc=GetActorLocation(me)
        if not myLoc then return false end

        local viewW,viewH=GetViewportSize(pc)
        local topOrigin=ScreenToCanvas({X=viewW*0.5,Y=0})
        local centerCanvas=ScreenToCanvas({X=viewW*0.5,Y=viewH*0.5})
        local frameBounds={CanvasBounds(viewW,viewH)}
        local camLoc,camYaw=GetCameraContext(pc)
        local camCos,camSin=nil,nil
        if camYaw~=nil then camCos,camSin=math.cos(camYaw),math.sin(camYaw) end

        for key,character in pairs(ClearVisionV2.EnemyCache) do
            if not IsValid(character) or not IsAlive(character) then
                ClearVisionV2.RemoveEnemy(key)
            else
                local headLoc,feetLoc=GetCharacterBounds(character)
                local worldLoc=nil
                if headLoc and feetLoc then
                    worldLoc={
                        X=((headLoc.X or 0)+(feetLoc.X or 0))*0.5,
                        Y=((headLoc.Y or 0)+(feetLoc.Y or 0))*0.5,
                        Z=((headLoc.Z or 0)+(feetLoc.Z or 0))*0.5,
                    }
                end
                local data=ClearVisionV2.EnemyWidgets[key]
                if not data then data=CreateEnemyWidget(key) end

                if data and headLoc and feetLoc and worldLoc then
                    local meta=ClearVisionV2.EnemyMeta[key] or {}
                    local isAI=meta.IsAI==true
                    if data.LastThemeAI~=isAI then ApplyEnemyTheme(data,isAI) end
                    local themeColor=isAI and COLORS.YellowBright or COLORS.BloodRedBright

                    local proj=ClearVisionV2._ProjectionCache[key]
                    if not proj then proj={Head={},Feet={}} ClearVisionV2._ProjectionCache[key]=proj end
                    local headOK,head=ProjectToCanvas(pc,headLoc,proj.Head)
                    local feetOK,feet=ProjectToCanvas(pc,feetLoc,proj.Feet)

                    local headInside=headOK and IsCanvasOnScreen(head,viewW,viewH,0,frameBounds)
                    local feetInside=feetOK and IsCanvasOnScreen(feet,viewW,viewH,0,frameBounds)
                    local bodyH=(headOK and feetOK and head and feet) and (feet.Y-head.Y) or nil
                    local inFront=true
                    if camLoc and camYaw~=nil and worldLoc then
                        local dx=(worldLoc.X or 0)-(camLoc.X or 0)
                        local dy=(worldLoc.Y or 0)-(camLoc.Y or 0)
                        inFront=(dx*(camCos or math.cos(camYaw))+dy*(camSin or math.sin(camYaw)))>0
                    end
                    local onScreen=inFront and headInside and feetInside and bodyH and bodyH>12 and bodyH<3000

                    local distance=DistanceMeters(myLoc,worldLoc)
                    local rounded=math.max(0,math.floor(distance+0.5))
                    if data and data.LastDistanceRounded ~= rounded then
                        data.LastDistanceRounded=rounded
                        data.LastDistanceText=tostring(rounded).."m"
                    end
                    local distText=(data and data.LastDistanceText) or (tostring(rounded).."m")

                    if onScreen then
                        -- Keep head/feet mapping exact; only the bracket geometry itself is 15% smaller.
                        local s=bodyH/REF_BODY_SPAN
                        local centerX=(head.X+feet.X)*0.5
                        local rootX=centerX-(REF_W*s*0.5)
                        local rootY=feet.Y-(REF_BODY_BOTTOM*s) -- exact foot/sole anchor

                        local name=meta.Name
                        if not name or name=="" then name=select(1,GetPlayerName(character)) end
                        name=tostring(name or "ENEMY")

                        if not data.LastScale or math.abs(data.LastScale-s)>0.003 or data.LastName~=name then
                            LayoutEnemy(data,s,name)
                            data.LastName=name
                            ApplyEnemyTheme(data,isAI)
                        end

                        if not data.LastX or math.abs(data.LastX-rootX)>0.2 or not data.LastY or math.abs(data.LastY-rootY)>0.2 then
                            pcall(function() data.RootSlot:SetPosition(V2(rootX,rootY)) end)
                            data.LastX,data.LastY=rootX,rootY
                        end

                        if data.LastRenderedName~=name then
                            SetTextValue(data.TitleText,name)
                            data.LastRenderedName=name
                        end

                        ApplyV2FeatureVisibility(data)

                        local health=GetHealthPercent(character)
                        if data.LastHealth==nil or math.abs(data.LastHealth-health)>0.01 or data.LastHealthAI~=isAI then
                            UpdateHealthSegments(data,health,isAI)
                            data.LastHealth=health
                            data.LastHealthAI=isAI
                        end

                        -- Top-origin snap line. Example Lua thickness=1.0; requested v3=1.5x.
                        if data.SnapLine and topOrigin and CV2Flag("EspV2SnapLine", true) then
                            SetLine(data.SnapLine,topOrigin.X,topOrigin.Y,head.X,head.Y,1.5)
                            SetSnapVisible(data,true)
                        elseif data.SnapLine then
                            SetSnapVisible(data,false)
                        end

                        -- Distance always sits below projected feet, independent of minimum font size.
                        local distFont=Clamp(60*s,13,42)
                        local distGap=Clamp(16*s,8,16)
                        local distanceTextColor=isAI and COLORS.BotRedText or COLORS.White
                        if CV2Flag("EspV2Distance", true) then
                            PlaceDistanceText(data,distText,distFont,feet.X,feet.Y+distGap+distFont*0.58,distanceTextColor)
                        else
                            SetDistanceVisible(data,false)
                        end
                        data.LastDistanceFont=distFont
                        SetRootVisible(data,true)
                    else
                        -- Off-screen: hide body-attached UI and top line, but keep a 360-degree
                        -- edge distance alert so targets behind/left/right still produce an on-screen cue.
                        SetRootVisible(data,false)
                        if data.SnapLine then SetSnapVisible(data,false) end
                        local angle=Get360Angle(pc,worldLoc,centerCanvas,camLoc,camYaw)
                        local edge=GetEdgePosition(angle,centerCanvas,viewW,viewH,48,frameBounds)
                        if edge and CV2Flag("EspV2Distance", true) and CV2Flag("EspV2Offscreen", true) then
                            local font=data.LastDistanceFont or 18
                            local distanceTextColor=isAI and COLORS.BotRedText or COLORS.White
                            PlaceDistanceText(data,distText,font,edge.X,edge.Y,distanceTextColor)
                        else
                            SetDistanceVisible(data,false)
                        end
                    end
                elseif data then
                    SetRootVisible(data,false)
                    if data.SnapLine then SetSnapVisible(data,false) end
                    SetDistanceVisible(data,false)
                end
            end
        end
        return true
    end

    function ClearVisionV2.RemoveTimers()
        -- Invalidate callbacks first; even if native RemoveGameTimer fails, stale
        -- closures immediately become no-ops.
        ClearVisionV2._TimerGeneration=(ClearVisionV2._TimerGeneration or 0)+1
        local owner = ClearVisionV2.TimerOwner
        if IsValid(owner) then
            if ClearVisionV2.ScanTimer then pcall(function() owner:RemoveGameTimer(ClearVisionV2.ScanTimer) end) end
            if ClearVisionV2.DrawTimer then pcall(function() owner:RemoveGameTimer(ClearVisionV2.DrawTimer) end) end
        end
        ClearVisionV2.ScanTimer=nil
        ClearVisionV2.DrawTimer=nil
        ClearVisionV2.TimerOwner=nil
    end

    function ClearVisionV2.Stop()
        ClearVisionV2.Active=false
        ClearVisionV2.RemoveTimers()
        for key,data in pairs(ClearVisionV2.EnemyWidgets) do
            if data then
                if data.Root then DestroyWidget(data.Root) end
                if data.SnapLine and data.SnapLine.Widget then DestroyWidget(data.SnapLine.Widget) end
                if data.DistanceText and data.DistanceText.Widget then DestroyWidget(data.DistanceText.Widget) end
                if data.DistanceTextBack and data.DistanceTextBack.Widget then DestroyWidget(data.DistanceTextBack.Widget) end
            end
            ClearVisionV2.EnemyWidgets[key]=nil
        end
        if ClearVisionV2.Counter and ClearVisionV2.Counter.Root then DestroyWidget(ClearVisionV2.Counter.Root) end
        ClearVisionV2.Counter=nil
        ClearVisionV2.EnemyCache={}
        ClearVisionV2.EnemyMeta={}
        ClearVisionV2._ProjectionCache={}
        ClearVisionV2.RealEnemyCount=0
        ClearVisionV2.BotEnemyCount=0
        ClearVisionV2._FrameSerial=0
        ClearVisionV2._CounterVisible=nil
        ClearVisionV2.Controller=nil
        ClearVisionV2.LocalPawn=nil
        ClearVisionV2.ESPCanvas=nil
        ClearVisionV2._SessionWorld=nil
        ClearVisionV2._SessionController=nil
        ClearVisionV2._SessionPawn=nil
        ClearVisionV2._SessionCanvas=nil

        local retryOwner=ClearVisionV2.StartRetryOwner
        local retryTimer=ClearVisionV2.StartRetryTimer
        ClearVisionV2.StartRetryOwner=nil
        ClearVisionV2.StartRetryTimer=nil
        if retryOwner and retryTimer and type(retryOwner.RemoveGameTimer)=="function" then
            pcall(function() retryOwner:RemoveGameTimer(retryTimer) end)
        end
        return true
    end

    function ClearVisionV2.Start()
        if not CV2Flag("EspV2Enabled", false) then return false end
        if ClearVisionV2.Active and ClearVisionV2.ScanTimer and ClearVisionV2.DrawTimer then return true end

        local pc=ResolveControllerFresh() or GetController()
        local me=ResolveLocalPawnFresh(pc) or GetLocalPawn(pc)
        if not IsValid(pc) or not IsValid(me) then return false end

        ClearVisionV2.Controller=pc
        ClearVisionV2.LocalPawn=me
        ClearVisionV2.ESPCanvas=nil
        if not ClearVisionV2.InitCanvas(true) then return false end
        if type(pc.AddGameTimer)~="function" then return false end

        ClearVisionV2.RemoveTimers()
        ClearVisionV2.Active=true
        ClearVisionV2.TimerOwner=pc
        ClearVisionV2._SessionWorld=GetWorldSafe()
        ClearVisionV2._SessionController=pc
        ClearVisionV2._SessionPawn=me
        ClearVisionV2._SessionCanvas=ClearVisionV2.ESPCanvas
        ClearVisionV2._FrameSerial=0
        ClearVisionV2._CounterVisible=nil
        ClearVisionV2._TimerGeneration=(ClearVisionV2._TimerGeneration or 0)+1
        local timerGeneration=ClearVisionV2._TimerGeneration

        pcall(ClearVisionV2.RefreshEnemies)
        pcall(ClearVisionV2.Update)

        local ok1,t1=pcall(function()
            return pc:AddGameTimer(ClearVisionV2.ScanInterval,true,function()
                if ClearVisionV2.Active and ClearVisionV2._TimerGeneration==timerGeneration then
                    pcall(ClearVisionV2.RefreshEnemies)
                end
            end)
        end)
        local ok2,t2=pcall(function()
            return pc:AddGameTimer(ClearVisionV2.DrawInterval,true,function()
                if ClearVisionV2.Active and ClearVisionV2._TimerGeneration==timerGeneration then
                    pcall(ClearVisionV2.Update)
                end
            end)
        end)

        if ok1 and t1 then ClearVisionV2.ScanTimer=t1 end
        if ok2 and t2 then ClearVisionV2.DrawTimer=t2 end

        if not ClearVisionV2.ScanTimer or not ClearVisionV2.DrawTimer then
            ClearVisionV2.Stop()
            return false
        end
        return true
    end

    function ClearVisionV2.ScheduleStart(owner)
        if not CV2Flag("EspV2Enabled", false) then return false end
        if ClearVisionV2.Active then return true end
        if ClearVisionV2.StartRetryTimer then return false end

        if ClearVisionV2.Start() then return true end

        if owner and type(owner.AddGameTimer)=="function" then
            ClearVisionV2.StartRetryOwner=owner
            local ok,timer=pcall(function()
                return owner:AddGameTimer(1.0,true,function()
                    if ClearVisionV2.Start() then
                        local o=ClearVisionV2.StartRetryOwner
                        local h=ClearVisionV2.StartRetryTimer
                        ClearVisionV2.StartRetryOwner=nil
                        ClearVisionV2.StartRetryTimer=nil
                        if o and h and type(o.RemoveGameTimer)=="function" then
                            pcall(function() o:RemoveGameTimer(h) end)
                        end
                    end
                end)
            end)
            if ok and timer then
                ClearVisionV2.StartRetryTimer=timer
                return false
            end
        end
        return false
    end

    function ClearVisionV2.SyncEnabled()
        if not CV2Flag("EspV2Enabled", false) then
            if ClearVisionV2.Active or ClearVisionV2.StartRetryTimer then
                ClearVisionV2.Stop()
            end
            return true
        end

        -- Match/session watchdog. Training -> Classic/TDM and respawns can replace
        -- the world/controller/pawn/canvas without immediately invalidating the old
        -- UObject. If any session identity changed, rebuild V2 on the new match.
        local currentWorld=GetWorldSafe()
        local currentPC=ResolveControllerFresh()
        local currentPawn=ResolveLocalPawnFresh(currentPC)
        local currentCanvas=ResolveCanvasFresh()

        if ClearVisionV2.Active then
            local stale=false
            if not IsValid(ClearVisionV2.TimerOwner) then stale=true end
            if IsValid(currentPC) and ClearVisionV2._SessionController~=currentPC then stale=true end
            if IsValid(currentPawn) and ClearVisionV2._SessionPawn~=currentPawn then stale=true end
            if IsValid(currentCanvas) and ClearVisionV2._SessionCanvas~=currentCanvas then stale=true end
            if currentWorld~=nil and ClearVisionV2._SessionWorld~=nil
                and currentWorld~=ClearVisionV2._SessionWorld then stale=true end

            if not stale then return true end

            ClearVisionV2._LastRestartReason="MATCH_SESSION_CHANGED"
            ClearVisionV2.Stop()
        end

        -- Seed only fresh objects. If the HUD/pawn is still loading, FastTick calls
        -- this again every 0.2 s, so Classic/TDM startup is retried automatically.
        if IsValid(currentPC) then ClearVisionV2.Controller=currentPC end
        if IsValid(currentPawn) then ClearVisionV2.LocalPawn=currentPawn end
        if IsValid(currentCanvas) then ClearVisionV2.ESPCanvas=currentCanvas end
        return ClearVisionV2.Start()
    end

    _G.ClearVisionV2Runtime = ClearVisionV2
    _G.ClearVisionV2Start = function() return ClearVisionV2.Start() end
    _G.ClearVisionV2Stop = function() return ClearVisionV2.Stop() end
    _G.ClearVisionV2Sync = function() return ClearVisionV2.SyncEnabled() end
    _G.ClearVisionV2Update = function() return ClearVisionV2.Update() end
    _G.GetClearVisionV2Status = function()
        local pc=ResolveControllerFresh()
        local pawn=ResolveLocalPawnFresh(pc)
        local canvas=ResolveCanvasFresh()
        return {
            Build=ClearVisionV2.Build,
            Enabled=CV2Flag("EspV2Enabled", false),
            Active=ClearVisionV2.Active==true,
            Controller=IsValid(pc),
            Pawn=IsValid(pawn),
            Canvas=IsValid(canvas),
            TimerOwner=IsValid(ClearVisionV2.TimerOwner),
            EnemyCount=(ClearVisionV2.RealEnemyCount or 0)+(ClearVisionV2.BotEnemyCount or 0),
            LastRestartReason=ClearVisionV2._LastRestartReason,
        }
    end
end)
-- END ESP V2

-- ==================== ESP :: esp_world.lua ====================
--[[============================================================
  ESP PACK  |  esp_world.lua
  ESP الأغراض: قنابل / سيارات / لوت / ثابت (عداد أعداء + حالة سلاح)
  نفس البلوكات الأصلية، بس صارت دوال قابلة للنداء بدل ما تكون مدفونة
  جوات حلقة MainLoop.
  ============================================================]]--

local UEnums = UEnums
local slua   = slua

local COLOR_PALETTE_7 = _G.ESP_COLOR_PALETTE or {
    [1] = {R=255, G=0,   B=0,   A=255},
    [2] = {R=255, G=255, B=255, A=255},
    [3] = {R=255, G=255, B=0,   A=255},
    [4] = {R=0,   G=255, B=0,   A=255},
    [5] = {R=0,   G=255, B=255, A=255},
    [6] = {R=0,   G=0,   B=255, A=255},
    [7] = {R=255, G=0,   B=255, A=255},
}

local function GetColorBy7(idx)
    if not idx or idx < 1 or idx > 7 then idx = 4 end
    return COLOR_PALETTE_7[idx] or {R=0, G=255, B=0, A=255}
end

local function Valid(obj)
    if not obj then return false end
    local ok, v = pcall(function() return slua and slua.isValid and slua.isValid(obj) end)
    return ok and v == true
end

local C_YELLOW = {R=255, G=255, B=0, A=255}

-- ===== القنابل =====
function _G.ESP_DrawThrowable(localPlayer, Cached_MyHUD)
-- ESP THROWABLE =====
        if _G.GTLModConfig.ThrowableEnabled then
            pcall(function()
                local MyHUD = Cached_MyHUD
                if Valid(MyHUD) then
                    if not _G.CachedGameplayStatics then _G.CachedGameplayStatics = import("GameplayStatics") end
                    if not _G.CachedActorClass_ForBomb then _G.CachedActorClass_ForBomb = import("Actor") end
                    if not _G.CachedProjArray then _G.CachedProjArray = slua.Array(UEnums.EPropertyClass.Object, _G.CachedActorClass_ForBomb) end
                    local ui_util = require("client.common.ui_util")
                    local gameInstance = ui_util and ui_util.GetGameInstance()
                    if gameInstance and _G.CachedGameplayStatics then
                        local curTime = os.clock()
                        local scanInterval = 0.5
                        local mode = _G.GTLModConfig.ThrowableScanMode or 0
                        if mode == 0 then scanInterval = 0.5
                        elseif mode == 10 then scanInterval = 10.0
                        elseif mode == 20 then scanInterval = 20.0
                        end

                        if not _G.LastThrowableScanTime or (curTime - _G.LastThrowableScanTime) >= scanInterval then
                            _G.LastThrowableScanTime = curTime
                            local allActors = _G.CachedGameplayStatics.GetAllActorsOfClass(gameInstance, _G.CachedActorClass_ForBomb, _G.CachedProjArray)
                            local activeThrowables = {}
                            local itemThrowables = {}
                            if allActors then
                                for _, actor in pairs(allActors) do
                                    if slua.isValid(actor) and not actor.bHidden and not actor.bTearOff then
                                        local isPendingKill = false
                                        pcall(function() if type(actor.IsPendingKill) == "function" then isPendingKill = actor:IsPendingKill() end end)
                                        if not isPendingKill then
                                            local nameLower = string.lower(tostring(actor))
                                            local bType = 0
                                            if string.find(nameLower, "smoke") then bType = 2
                                            elseif string.find(nameLower, "burn") or string.find(nameLower, "molotov") then bType = 3
                                            elseif string.find(nameLower, "grenade") then bType = 1 end
                                            if bType > 0 then
                                                if string.find(nameLower, "projectile") or string.find(nameLower, "thrown") then
                                                    table.insert(activeThrowables, {act = actor, type = bType})
                                                else
                                                    table.insert(itemThrowables, {act = actor, type = bType})
                                                end
                                            end
                                        end
                                    end
                                end
                            end
                            _G.CachedActiveThrowables = activeThrowables
                            _G.CachedItemThrowables = itemThrowables
                        end

                        local function DrawThrowables(throwableList, isItem, maxDist)
                            if not throwableList then return end
                            for _, item in ipairs(throwableList) do
                                local throwable = item.act
                                local bType = item.type
                                if slua.isValid(throwable) and not throwable.bHidden then
                                    local isPendingKill = false
                                    pcall(function() if type(throwable.IsPendingKill) == "function" then isPendingKill = throwable:IsPendingKill() end end)
                                    if not isPendingKill then
                                        local skipDraw = false
                                        if isItem and _G.CachedActiveThrowables then
                                            pcall(function()
                                                local loc1 = type(throwable.K2_GetActorLocation) == "function" and throwable:K2_GetActorLocation()
                                                if loc1 then
                                                    for _, actItem in ipairs(_G.CachedActiveThrowables) do
                                                        local activeT = actItem.act
                                                        if slua.isValid(activeT) then
                                                            local loc2 = type(activeT.K2_GetActorLocation) == "function" and activeT:K2_GetActorLocation()
                                                            if loc2 then
                                                                local dx = loc1.X - loc2.X
                                                                local dy = loc1.Y - loc2.Y
                                                                local dz = loc1.Z - loc2.Z
                                                                if math.sqrt(dx*dx + dy*dy + dz*dz) < 150 then skipDraw = true; break end
                                                            end
                                                        end
                                                    end
                                                end
                                            end)
                                        end
                                        if not skipDraw then
                                            local distM = 0
                                            pcall(function() distM = localPlayer:GetDistanceTo(throwable) / 100 end)
                                            if distM > 0 and distM <= maxDist then
                                                local displayName = ""
                                                local color = nil
                                                local zOffset = isItem and 15 or 25
                                                local colorIdx = 4
                                                local __allowed = false
                                                if bType == 1 then
                                                    if _G.GTLModConfig.ThrowableGrenade then
                                                        __allowed = true
                                                        displayName = isItem and "Grenade" or "GRENADE"
                                                        colorIdx = _G.GTLModConfig.ThrowableColor_Grenade or 4
                                                        color = GetColorBy7(colorIdx)
                                                    end
                                                elseif bType == 2 then
                                                    if _G.GTLModConfig.ThrowableSmoke then
                                                        __allowed = true
                                                        displayName = isItem and "Smoke" or "SMOKE"
                                                        colorIdx = _G.GTLModConfig.ThrowableColor_Smoke or 4
                                                        color = GetColorBy7(colorIdx)
                                                    end
                                                elseif bType == 3 then
                                                    if _G.GTLModConfig.ThrowableMolotov then
                                                        __allowed = true
                                                        displayName = isItem and "Molotov" or "MOLOTOV"
                                                        colorIdx = _G.GTLModConfig.ThrowableColor_Molotov or 4
                                                        color = GetColorBy7(colorIdx)
                                                    end
                                                end
                                                if __allowed and color then
                                                    local text = string.format("%s [%dm]", displayName, math.floor(distM))
                                                    local curGameTime = 0
                                                    pcall(function() curGameTime = _G.CachedGameplayStatics.GetTimeSeconds(gameInstance) end)
                                                    local shouldTimerRun = not isItem
                                                    if isItem then
                                                        pcall(function()
                                                            if throwable.bIsPinPulled or throwable.bPinPulled or (type(throwable.IsPinPulled) == "function" and throwable:IsPinPulled()) then
                                                                shouldTimerRun = true
                                                            end
                                                        end)
                                                    end
                                                    if shouldTimerRun and curGameTime > 0 then
                                                        local timeLeft = -1
                                                        pcall(function()
                                                            if type(throwable.GetExplosionTime) == "function" then timeLeft = throwable:GetExplosionTime() - curGameTime
                                                            elseif throwable.ExplosionTime then timeLeft = throwable.ExplosionTime - curGameTime
                                                            elseif throwable.ExplodeTime then timeLeft = throwable.ExplodeTime - curGameTime end
                                                        end)
                                                        if timeLeft == -1 or timeLeft > 100 then
                                                            _G.ActiveThrowableTimers = _G.ActiveThrowableTimers or {}
                                                            local id = tostring(throwable)
                                                            if not _G.ActiveThrowableTimers[id] then _G.ActiveThrowableTimers[id] = curGameTime end
                                                            local elapsed = curGameTime - _G.ActiveThrowableTimers[id]
                                                            local maxTime = 5.0
                                                            if bType == 1 then maxTime = 7.0
                                                            elseif bType == 2 then maxTime = 45.0
                                                            elseif bType == 3 then maxTime = 12.0 end
                                                            timeLeft = maxTime - elapsed
                                                        end
                                                        if timeLeft < 0 then timeLeft = 0 end
                                                        if timeLeft > 0.1 then
                                                            text = string.format("%s (%.1fs)", text, timeLeft)
                                                            if bType == 1 and timeLeft <= 1.5 then
                                                                color = {R=255, G=165, B=0, A=255}
                                                            end
                                                        end
                                                    end
                                                    pcall(function()
                                                        if _G.ActiveThrowableTimers then
                                                            for k, v in pairs(_G.ActiveThrowableTimers) do
                                                                if (curGameTime - v) > 60.0 then _G.ActiveThrowableTimers[k] = nil end
                                                            end
                                                        end
                                                    end)
                                                    local dynamicScale = math.max(0.6, 1.1 - (distM / maxDist))
                                                    MyHUD:AddDebugText(text, throwable, 0.3, {X=0, Y=0, Z=zOffset}, {X=0, Y=0, Z=zOffset}, color, true, false, true, nil, dynamicScale, true)
                                                end
                                            end
                                        end
                                    end
                                end
                            end
                        end

                        DrawThrowables(_G.CachedItemThrowables, true, 50)
                        DrawThrowables(_G.CachedActiveThrowables, false, 150)
                    end
                end
            end)
        end

end

-- ===== السيارات =====
function _G.ESP_DrawVehicle(localPlayer, Cached_MyHUD)
-- ESP VEHICLE =====
        if _G.GTLModConfig.VehicleEnabled then
            pcall(function()
                local MyHUD = Cached_MyHUD
                if Valid(MyHUD) then
                    if not _G.CachedGameplayStatics then _G.CachedGameplayStatics = import("GameplayStatics") end
                    if not _G.CachedActorClass_ForVehicle then _G.CachedActorClass_ForVehicle = import("STExtraVehicleBase") end
                    if not _G.CachedVehicleArray then _G.CachedVehicleArray = slua.Array(UEnums.EPropertyClass.Object, _G.CachedActorClass_ForVehicle) end
                    local ui_util = require("client.common.ui_util")
                    local gameInstance = ui_util and ui_util.GetGameInstance()
                    if gameInstance and _G.CachedGameplayStatics then
                        local curTime = os.clock()
                        if not _G.LastVehicleScanTime or (curTime - _G.LastVehicleScanTime) > 1.0 then
                            _G.LastVehicleScanTime = curTime
                            local allVehicles = _G.CachedGameplayStatics.GetAllActorsOfClass(gameInstance, _G.CachedActorClass_ForVehicle, _G.CachedVehicleArray)
                            local activeVehicles = {}
                            if allVehicles then
                                for _, veh in pairs(allVehicles) do
                                    if slua.isValid(veh) and not veh.bHidden and not veh.bTearOff then
                                        local isPendingKill = false
                                        pcall(function() if type(veh.IsPendingKill) == "function" then isPendingKill = veh:IsPendingKill() end end)
                                        if not isPendingKill then
                                            local vehName = "Kendaraan"
                                            pcall(function()
                                                if type(veh.GetVehicleName) == "function" then vehName = veh:GetVehicleName()
                                                elseif veh.VehicleName then vehName = veh.VehicleName end
                                            end)
                                            local nameLower = string.lower(tostring(vehName) .. tostring(veh))
                                            local displayName = "Kendaraan"
                                            if string.find(nameLower, "uaz") then displayName = "UAZ"
                                            elseif string.find(nameLower, "dacia") then displayName = "Dacia"
                                            elseif string.find(nameLower, "buggy") then displayName = "Buggy"
                                            elseif string.find(nameLower, "mirado") then displayName = "Mirado"
                                            elseif string.find(nameLower, "bike") or string.find(nameLower, "motor") then displayName = "Motor"
                                            elseif string.find(nameLower, "scooter") then displayName = "Scooter"
                                            elseif string.find(nameLower, "coupe") then displayName = "Coupe RB"
                                            elseif string.find(nameLower, "brdm") then displayName = "BRDM"
                                            elseif string.find(nameLower, "boat") or string.find(nameLower, "aquarail") then displayName = "Perahu"
                                            elseif string.find(nameLower, "glider") then displayName = "Glider"
                                            else displayName = "Kendaraan" end
                                            table.insert(activeVehicles, {act = veh, name = displayName})
                                        end
                                    end
                                end
                            end
                            _G.CachedVehicles = activeVehicles
                        end

                        if _G.CachedVehicles then
                            for _, item in ipairs(_G.CachedVehicles) do
                                local veh = item.act
                                if slua.isValid(veh) and not veh.bHidden then
                                    local isPendingKill = false
                                    pcall(function() if type(veh.IsPendingKill) == "function" then isPendingKill = veh:IsPendingKill() end end)
                                    if not isPendingKill then
                                        local isShow = false
                                        local colorKey = "VehicleColor_Other"
                                        if item.name == "Dacia" then isShow = _G.GTLModConfig.VehicleShowDacia; colorKey = "VehicleColor_Dacia"
                                        elseif item.name == "UAZ" then isShow = _G.GTLModConfig.VehicleShowUAZ; colorKey = "VehicleColor_UAZ"
                                        elseif item.name == "Buggy" then isShow = _G.GTLModConfig.VehicleShowBuggy; colorKey = "VehicleColor_Buggy"
                                        elseif item.name == "Coupe RB" then isShow = _G.GTLModConfig.VehicleShowCoupe; colorKey = "VehicleColor_Coupe"
                                        elseif item.name == "Mirado" then isShow = _G.GTLModConfig.VehicleShowMirado; colorKey = "VehicleColor_Mirado"
                                        elseif item.name == "Motor" or item.name == "Scooter" then isShow = _G.GTLModConfig.VehicleShowMotor; colorKey = "VehicleColor_Motor"
                                        else isShow = _G.GTLModConfig.VehicleShowOther; colorKey = "VehicleColor_Other" end
                                        if isShow then
                                            local distM = 0
                                            pcall(function() distM = localPlayer:GetDistanceTo(veh) / 100 end)
                                            if distM > 0 and distM <= 300 then
                                                local hpStr = ""
                                                pcall(function()
                                                    local hp = veh.HP or (type(veh.GetHP) == "function" and veh:GetHP()) or 100
                                                    local maxHp = veh.HPMax or (type(veh.GetHPMax) == "function" and veh:GetHPMax()) or 100
                                                    if maxHp > 0 then hpStr = string.format(" [%d%%]", math.floor((hp/maxHp)*100)) end
                                                end)
                                                local text = string.format("%s%s [%dm]", item.name, hpStr, math.floor(distM))
                                                local vehColor = GetColorBy7(_G.GTLModConfig[colorKey] or 4)
                                                local dynamicScale = math.max(0.6, 1.1 - (distM / 500))
                                                MyHUD:AddDebugText(text, veh, 0.3, {X=0, Y=0, Z=50}, {X=0, Y=0, Z=50}, vehColor, true, false, true, nil, dynamicScale, true)
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end)
        end

end

-- ===== اللوت =====
function _G.ESP_DrawLoot(localPlayer, Cached_MyHUD)
-- ESP LOOT =====
        if _G.GTLModConfig.EspLoot then
            pcall(function()
                local MyHUD = Cached_MyHUD
                if Valid(MyHUD) then
                    if not _G.CachedGameplayStatics then _G.CachedGameplayStatics = import("GameplayStatics") end
                    if not _G.CachedActorClass_ForLoot then _G.CachedActorClass_ForLoot = import("Actor") end
                    if not _G.CachedLootArray then _G.CachedLootArray = slua.Array(UEnums.EPropertyClass.Object, _G.CachedActorClass_ForLoot) end
                    local ui_util = require("client.common.ui_util")
                    local gameInstance = ui_util and ui_util.GetGameInstance()
                    if gameInstance and _G.CachedGameplayStatics then
                        local curTime = os.clock()
                        local scanInterval = 0.5
                        local mode = _G.GTLModConfig.LootScanMode or 0
                        if mode == 0 then scanInterval = 0.5
                        elseif mode == 10 then scanInterval = 10.0
                        elseif mode == 20 then scanInterval = 20.0
                        end

                        if not _G.LastLootScanTime or (curTime - _G.LastLootScanTime) >= scanInterval then
                            _G.LastLootScanTime = curTime
                            local allActors = _G.CachedGameplayStatics.GetAllActorsOfClass(gameInstance, _G.CachedActorClass_ForLoot, _G.CachedLootArray)
                            local lootItems = {}
                            local lootKeywords = {
    ["m416"] = {name = "M416", toggle = "LootShowM416", colorKey = "LootColor_M416"},
    ["aug"] = {name = "AUG", toggle = "LootShowAUG", colorKey = "LootColor_AUG"},
    ["akm"] = {name = "AKM", toggle = "LootShowAKM", colorKey = "LootColor_AKM"},
    ["m24"] = {name = "M24", toggle = "LootShowM24", colorKey = "LootColor_M24"},
    ["m249"] = {name = "M249", toggle = "LootShowM249", colorKey = "LootColor_M249"},
    ["ump45"] = {name = "UMP45", toggle = "LootShowUMP", colorKey = "LootColor_UMP"},
    ["ump"] = {name = "UMP45", toggle = "LootShowUMP", colorKey = "LootColor_UMP"},
    ["dbs"] = {name = "DBS", toggle = "LootShowDBS", colorKey = "LootColor_DBS"},
    ["s12k"] = {name = "S12K", toggle = "LootShowS12K", colorKey = "LootColor_S12K"},
    ["s12"] = {name = "S12K", toggle = "LootShowS12K", colorKey = "LootColor_S12K"},
}
                            local level3Items = {
    ["vest"] = {name = "Vest Lv3", toggle = "LootShowVest3", colorKey = "LootColor_Vest3"},
    ["armor"] = {name = "Vest Lv3", toggle = "LootShowVest3", colorKey = "LootColor_Vest3"},
    ["helmet"] = {name = "Helm Lv3", toggle = "LootShowHelmet3", colorKey = "LootColor_Helmet3"},
    ["helm"] = {name = "Helm Lv3", toggle = "LootShowHelmet3", colorKey = "LootColor_Helmet3"},
    ["bag 3"] = {name = "Bag Lv3", toggle = "LootShowBag3", colorKey = "LootColor_Bag3"},
    ["backpack 3"] = {name = "Bag Lv3", toggle = "LootShowBag3", colorKey = "LootColor_Bag3"},
    ["bag_lv3"] = {name = "Bag Lv3", toggle = "LootShowBag3", colorKey = "LootColor_Bag3"},
    ["backpack_lv3"] = {name = "Bag Lv3", toggle = "LootShowBag3", colorKey = "LootColor_Bag3"},
}

                            if allActors then
                                for _, actor in pairs(allActors) do
                                    if slua.isValid(actor) and not actor.bHidden and not actor.bTearOff then
                                        local isPendingKill = false
                                        pcall(function() if type(actor.IsPendingKill) == "function" then isPendingKill = actor:IsPendingKill() end end)
                                        if not isPendingKill then
                                            local actorName = ""
                                            pcall(function()
                                                if type(actor.GetName) == "function" then actorName = actor:GetName()
                                                elseif actor.Name then actorName = actor.Name
                                                else actorName = tostring(actor) end
                                            end)
                                            local lowerName = string.lower(actorName)
                                            if lowerName == "" then lowerName = string.lower(tostring(actor)) end

                                            local displayInfo = nil
                                            local matched = false

                                            for keyword, info in pairs(lootKeywords) do
                                                if string.find(lowerName, keyword, 1, true) then
                                                    displayInfo = info
                                                    matched = true
                                                    break
                                                end
                                            end

                                            if not matched then
                                                for keyword, info in pairs(level3Items) do
                                                    if string.find(lowerName, keyword, 1, true) and string.find(lowerName, "3", 1, true) then
                                                        displayInfo = info
                                                        matched = true
                                                        break
                                                    end
                                                end
                                            end

                                            if matched and displayInfo then
                                                table.insert(lootItems, {act = actor, info = displayInfo})
                                            end
                                        end
                                    end
                                end
                            end
                            _G.CachedLootItems = lootItems
                        end

                        if _G.CachedLootItems then
                            for _, item in ipairs(_G.CachedLootItems) do
                                local loot = item.act
                                if slua.isValid(loot) and not loot.bHidden then
                                    local distM = 0
                                    pcall(function() distM = localPlayer:GetDistanceTo(loot) / 100 end)
                                    if distM > 0 and distM <= 100 then
                                        local displayName = item.info.name
                                        local toggle = item.info.toggle
                                        if (not toggle) or _G.GTLModConfig[toggle] then
                                        local colorIdx = _G.GTLModConfig[item.info.colorKey] or 4
                                        local color = GetColorBy7(colorIdx)
                                        local dynamicScale = math.max(0.5, 1.0 - (distM / 100))
                                        MyHUD:AddDebugText(
                                            string.format("%s [%dm]", displayName, math.floor(distM)),
                                            loot,
                                            0.3,
                                            {X=0, Y=0, Z=30},
                                            {X=0, Y=0, Z=30},
                                            color,
                                            true, false, true, nil, dynamicScale, true
                                        )
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end)
        end

end

-- ===== ثابت (عداد أعداء + حالة سلاح) =====
function _G.ESP_DrawStatic(localPlayer, Cached_MyHUD, pc, allCharacters)
-- ESP STATIC =====
        if _G.GTLModConfig.EspStatic then
            pcall(function()
                local MyHUD = Cached_MyHUD
                if not Valid(MyHUD) then return end

                -- ESP ENEMY COUNT
                if _G.GTLModConfig.EspEnemyCount then
                    local function GetRainbowColor()
                        local time = os.clock()
                        local r = math.sin(time * 0.8) * 0.5 + 0.5
                        local g = math.sin(time * 0.8 + 2.094) * 0.5 + 0.5
                        local b = math.sin(time * 0.8 + 4.188) * 0.5 + 0.5
                        return { R = math.floor(r * 255), G = math.floor(g * 255), B = math.floor(b * 255), A = 255 }
                    end

                    local myTeamId = localPlayer.TeamID or localPlayer:GetTeamID() or 0
                    local myPos = localPlayer:K2_GetActorLocation()
                    local maxDist = 35000
                    local realCount = 0
                    local aiCount = 0

                    for _, tPawn in pairs(allCharacters) do
                        if slua.isValid(tPawn) and tPawn ~= localPlayer then
                            local targetTeamId = tPawn.TeamID or tPawn:GetTeamID() or 0
                            if targetTeamId ~= myTeamId then
                                local enemyPos = tPawn:K2_GetActorLocation()
                                if enemyPos then
                                    local dx = enemyPos.X - myPos.X
                                    local dy = enemyPos.Y - myPos.Y
                                    local dz = enemyPos.Z - myPos.Z
                                    local dist = math.sqrt(dx*dx + dy*dy + dz*dz)
                                    if dist <= maxDist then
                                        local isAI = false
                                        if tPawn.bIsAI == true or tPawn.IsAI == true then isAI = true end
                                        if not isAI then
                                            local pState = tPawn.PlayerState or (type(tPawn.GetPlayerState) == "function" and tPawn:GetPlayerState())
                                            if slua.isValid(pState) then
                                                if pState.bIsABot == true or pState.bIsBot == true then isAI = true end
                                                local playerID = pState.PlayerId or pState.PlayerID
                                                if playerID and (playerID == 0 or playerID < 10000) then isAI = true end
                                                local exactPing = pState.ExactPing or pState.Ping
                                                if exactPing and exactPing == 0 then isAI = true end
                                            else isAI = true end
                                        end
                                        if isAI then aiCount = aiCount + 1 else realCount = realCount + 1 end
                                    end
                                end
                            end
                        end
                    end

                    local color = GetRainbowColor()
                    local totalEnemy = realCount + aiCount
                    local text = totalEnemy > 0 and string.format("❮ ENEMY : %d ❯", totalEnemy) or " ❮ CLEAR ENEMY || MLFOC❯"
                    MyHUD:AddDebugText(text, localPlayer, 1.05, {X=0, Y=0, Z=150}, {X=0, Y=0, Z=150}, color, true, false, true, nil, 1.2, true)
                end

                -- ESP WEAPON & STATUS ENEMY
                if _G.GTLModConfig.EspWeaponStatus then
                    local ui_util = require("client.common.ui_util")
                    local viewportSize = ui_util and ui_util.GetViewportSize()
                    if viewportSize then
                        local centerX = viewportSize.X * 0.5
                        local centerY = viewportSize.Y * 0.5
                        local FOV_RADIUS = (10 / 100.0) * (viewportSize.X / 2.0)
                        local FVector2D = import("Vector2D")
                        local bestTarget = nil
                        local bestDist = 999999

                        for _, enemy in pairs(allCharacters) do
                            if Valid(enemy) and enemy ~= localPlayer and enemy.TeamID ~= localPlayer.TeamID then
                                local ePos = enemy:K2_GetActorLocation()
                                if ePos then
                                    local screen = FVector2D()
                                    if pc:ProjectWorldLocationToScreen(ePos, screen, false) and screen.X > 0 and screen.Y > 0 then
                                        local dx = screen.X - centerX
                                        local dy = screen.Y - centerY
                                        local distScreen = math.sqrt(dx*dx + dy*dy)
                                        if distScreen <= FOV_RADIUS then
                                            local dist3D = localPlayer:GetDistanceTo(enemy)
                                            if dist3D < bestDist then
                                                bestDist = dist3D
                                                bestTarget = enemy
                                            end
                                        end
                                    end
                                end
                            end
                        end

                        if Valid(bestTarget) then
                            local distM = math.floor(bestDist / 100)
                            local hp = bestTarget.Health or 100
                            local maxHp = bestTarget.HealthMax or 100
                            local hpPercent = maxHp > 0 and math.floor((hp / maxHp) * 100) or 0
                            local isKnock = (hp <= 0 or bestTarget.HealthStatus == 1)

                            local weaponName = "Tangan Kosong"
                            local eWeapon = nil
                            if bestTarget.CurrentWeapon then eWeapon = bestTarget.CurrentWeapon
                            elseif type(bestTarget.GetCurrentWeapon) == "function" then eWeapon = bestTarget:GetCurrentWeapon()
                            elseif bestTarget.WeaponManagerComponent then eWeapon = bestTarget.WeaponManagerComponent.CurrentWeaponReplicated end
                            if Valid(eWeapon) and type(eWeapon.GetWeaponName) == "function" then weaponName = eWeapon:GetWeaponName() end

                            local statusText = isKnock and " [K]" or ""
                            local text = string.format("%s | %dm | %d%% HP%s", weaponName, distM, hpPercent, statusText)
                            MyHUD:AddDebugText(text, bestTarget, 0.15, {X=0, Y=0, Z=-50}, {X=0, Y=0, Z=-50}, C_YELLOW, true, false, true, nil, 0.8, true)
                        end
                    end
                end
            end)
        end
end

-- ==================== ESP :: esp_menu.lua ====================
--[[============================================================
  ESP PACK  |  esp_menu.lua
  قائمة إعدادات ESP كاملة (نفس مفاتيح السورس وبنفس الترتيب والليبلات).
  في وضعين:
   1) ESP_MENU  = وصف محايد (Title + Items) → أي واجهة تقدر ترسمه.
   2) ESP_BuildNativeStack(AliasMap) = يرجّع ستاك جاهز لمينيو اللعبة
      الأصلي (client.slua.umg.NewSetting / AliasMap) — drop-in.
  كل الـ Set بتمرق على ESP_Set → يعني بتتزامن مع ESP_Apply تلقائيًا.
  ============================================================]]--

local C7_TEXT  = {"Red","White","Yellow","Green","Cyan","Blue","Purple"}
local C7_VALUE = {1, 2, 3, 4, 5, 6, 7}
local SCAN_TEXT  = {"Always On","Per 10 Detik","Per 20 Detik"}
local SCAN_VALUE = {0, 10, 20}

local function C(key, label)
    return { Key = key, Text = "      " .. label, Type = "select",
             Values = C7_VALUE, Labels = C7_TEXT, Default = 4 }
end

_G.ESP_MENU = {
    { Title = "❏ SETTING ESP (MAIN)", Items = {
        { Key = "Enabled",         Text = "ESP ON / OFF",              Type = "toggle" },
        { Key = "ShowPlayerCount", Text = "   PLAYER / BOT COUNTER",   Type = "toggle" },
        { Key = "ShowName",        Text = "   PLAYER NAME",            Type = "toggle" },
        { Key = "ShowDistance",    Text = "   DISTANCE",               Type = "toggle" },
        { Key = "ShowHealthBar",   Text = "   HEALTH BAR",             Type = "toggle" },
        { Key = "ShowTeamColor",   Text = "   TEAM COLOR",             Type = "toggle" },
        { Key = "ShowWeaponIcon",  Text = "   WEAPON ICON",            Type = "toggle" },
        { Key = "ShowSnapline",    Text = "   SNAPLINE (MAY LAG)",     Type = "toggle" },
    }},

    { Title = "▶ GTL ESP ✥ (CLEAR VISION)", Items = {
        { Key = "ClearVision", Text = "GTL ESP ON / OFF",           Type = "toggle" },
        { Key = "CvCounter",   Text = "   PLAYER / BOT COUNTER",    Type = "toggle" },
        { Key = "CvName",      Text = "   PLAYER NAME",             Type = "toggle" },
        { Key = "CvHealth",    Text = "   HEALTH BLOCKS",           Type = "toggle" },
        { Key = "CvBracket",   Text = "   ESP / BOX",               Type = "toggle" },
        { Key = "CvSnapLine",  Text = "   ESP LINE (MAY LAG!)",     Type = "toggle" },
    }},

    { Title = "▶ ANIME CORNER BOX", Items = {
        { Key = "CornerBox", Text = "CORNER BOX ESP",              Type = "toggle" },
    }},

    { Title = "▶ GRENADE WARNING!! (Grenade, Smoke, Molotov)", Items = {
        { Key = "Throwable",  Text = "THROWABLE ESP",              Type = "toggle" },
        { Key = "Grenade",    Text = "   Grenade",                 Type = "toggle" },
        C("ColorGrenade", "Grenade colour"),
        { Key = "Smoke",      Text = "   Smoke",                   Type = "toggle" },
        C("ColorSmoke", "Smoke colour"),
        { Key = "Molotov",    Text = "   Molotov",                 Type = "toggle" },
        C("ColorMolotov", "Molotov colour"),
        { Key = "ThrowableScan", Text = "   Timer Scan Throwable", Type = "select",
          Values = SCAN_VALUE, Labels = SCAN_TEXT, Default = 0 },
    }},

    { Title = "▶ ESP VEHICLE", Items = {
        { Key = "Vehicle",       Text = "VEHICLE ESP",             Type = "toggle" },
        { Key = "VehicleDacia",  Text = "   Show Dacia",           Type = "toggle" },
        C("ColorDacia", "Colour Dacia"),
        { Key = "VehicleUAZ",    Text = "   Show UAZ",             Type = "toggle" },
        C("ColorUAZ", "Colour UAZ"),
        { Key = "VehicleBuggy",  Text = "   Show Buggy",           Type = "toggle" },
        C("ColorBuggy", "Colour Buggy"),
        { Key = "VehicleCoupe",  Text = "   Show Coupe RB",        Type = "toggle" },
        C("ColorCoupe", "Colour Coupe"),
        { Key = "VehicleMirado", Text = "   Show Mirado",          Type = "toggle" },
        C("ColorMirado", "Colour Mirado"),
        { Key = "VehicleMotor",  Text = "   Show Motor/Scooter",   Type = "toggle" },
        C("ColorMotor", "Colour Motor"),
        { Key = "VehicleOther",  Text = "   Show Lainnya",         Type = "toggle" },
        C("ColorOther", "Colour Lainnya"),
    }},

    { Title = "▶ ESP ITEM (LOCATION)", Items = {
        { Key = "Loot",       Text = "ITEM ESP",                   Type = "toggle" },
        { Key = "LootM416",   Text = "   M416",                    Type = "toggle" },
        C("ColorM416", "Colour M416"),
        { Key = "LootAUG",    Text = "   AUG",                     Type = "toggle" },
        C("ColorAUG", "Colour AUG"),
        { Key = "LootAKM",    Text = "   AKM",                     Type = "toggle" },
        C("ColorAKM", "Colour AKM"),
        { Key = "LootM24",    Text = "   M249",                    Type = "toggle" },
        C("ColorM24", "Colour M24"),
        { Key = "LootUMP",    Text = "   UMP45",                   Type = "toggle" },
        C("ColorUMP", "Colour UMP"),
        { Key = "LootDBS",    Text = "   DBS",                     Type = "toggle" },
        C("ColorDBS", "Colour DBS"),
        { Key = "LootS12K",   Text = "   S12K",                    Type = "toggle" },
        C("ColorS12K", "Colour S12K"),
        { Key = "LootVest3",  Text = "   Vest Lv3",                Type = "toggle" },
        C("ColorVest3", "Colour Vest Lv 3"),
        { Key = "LootHelmet3",Text = "   Helm Lv 3",               Type = "toggle" },
        C("ColorHelmet3", "Colour Helm Lv3"),
        { Key = "LootBag3",   Text = "   Bag Lv 3",                Type = "toggle" },
        C("ColorBag3", "Colour Bag Lv3"),
        { Key = "LootScan",   Text = "   Timer Scan Loot",         Type = "select",
          Values = SCAN_VALUE, Labels = SCAN_TEXT, Default = 0 },
    }},

    { Title = "▶ ESP STATIC / INFO", Items = {
        { Key = "Static",       Text = "STATIC BLOCK",             Type = "toggle" },
        { Key = "EnemyCount",   Text = "   ❮ ENEMY COUNT ❯",       Type = "toggle" },
        { Key = "WeaponStatus", Text = "   WEAPON & STATUS",       Type = "toggle" },
    }},
}

-- ===== 1) مينيو اللعبة الأصلي (AliasMap) — drop-in =====
function _G.ESP_BuildNativeStack(AliasMap)
    if not AliasMap then return {} end
    local stack = {}

    for _, group in ipairs(_G.ESP_MENU) do
        stack[#stack + 1] = {
            Key = "ESPG_" .. tostring(#stack + 1),
            UI = AliasMap.Title,
            Text = group.Title,
        }
        for _, item in ipairs(group.Items) do
            local k = item.Key
            if item.Type == "select" then
                stack[#stack + 1] = {
                    Key = "ESPK_" .. k,
                    UI = AliasMap.Switcher,
                    Text = item.Text,
                    SwitcherText = item.Labels,
                    SwitcherValue = item.Values,
                    GetFunc = function()
                        local v = _G.ESP_Get(k)
                        if v == nil then v = item.Default end
                        return v
                    end,
                    SetFunc = function(_, v)
                        _G.ESP_Set(k, v)
                        _G.ESP_Sync()
                        return true
                    end
                }
            else
                stack[#stack + 1] = {
                    Key = "ESPK_" .. k,
                    UI = AliasMap.Switcher,
                    Text = item.Text,
                    GetFunc = function() return _G.ESP_Get(k) == true end,
                    SetFunc = function(_, v)
                        _G.ESP_Set(k, v == true)
                        _G.ESP_Sync()
                        return true
                    end
                }
            end
        end
    end

    return stack
end

-- ===== 2) لأي واجهة تانية: مرّر مفتاح ومربّع/قيمة =====
function _G.ESP_MenuItemCount()
    local n = 0
    for _, g in ipairs(_G.ESP_MENU) do n = n + #g.Items end
    return n
end

-- ==================== ESP :: esp_runtime.lua ====================
--[[============================================================
  ESP PACK  |  esp_runtime.lua
  محرك التشغيل: بيشغّل/بيوقف كل الأنظمة حسب ESP_CFG وبيدير التِك.
  بيعطي: ESP_Init() / ESP_Start() / ESP_Stop() / ESP_Sync() / ESP_Tick()
  ============================================================]]--

_G.ESP_RT = _G.ESP_RT or { Started = false, HookPC = nil, Ticked = 0 }

local function GetPC()
    local pc = nil
    if _G.PlayerMapMarker and _G.PlayerMapMarker.GetMyPlayerController then
        pc = _G.PlayerMapMarker.GetMyPlayerController()
    end
    if not pc then
        pcall(function()
            local GDP = require("GameLua.GameCore.Data.GameplayData")
            if GDP and GDP.GetPlayerController then pc = GDP.GetPlayerController() end
        end)
    end
    return pc
end

local function GetLocalPlayer(pc)
    local lp = nil
    pcall(function()
        if pc and pc.GetPlayerCharacterSafety then lp = pc:GetPlayerCharacterSafety() end
        if not lp then
            local GDP = require("GameLua.GameCore.Data.GameplayData")
            if GDP and GDP.GetPlayerCharacter then lp = GDP.GetPlayerCharacter() end
        end
    end)
    return lp
end

-- نفس منطق _SyncESPState من السورس
function _G.ESP_Sync()
    local c = _G.ESP_CFG
    _G.ESP_Apply()

    local anyESP = c.ShowSnapline or c.ShowName or c.ShowDistance
                   or c.ShowHealthBar or c.ShowWeaponIcon or c.ShowTeamColor or c.Enabled

    if _G.PlayerMapMarker then
        _G.PlayerMapMarker.bUseSnapLines = c.ShowSnapline or false
        _G.PlayerMapMarker.bShowDistance = c.ShowDistance or false
        if anyESP or c.ShowPlayerCount then
            if not _G.PlayerMapMarker.bActive then pcall(_G.PlayerMapMarker.Start) end
        else
            if _G.PlayerMapMarker.bActive then pcall(_G.PlayerMapMarker.Stop) end
        end
    end

    if _G.ESP then
        if c.CornerBox then
            if not _G.ESP.bActive then pcall(_G.ESP.Start) end
        else
            if _G.ESP.bActive then pcall(_G.ESP.Stop) end
        end
    end

    if _G.RedBoxOverlay then
        if c.ShowPlayerCount then
            if not _G.RedBoxOverlay.bActive then pcall(_G.RedBoxOverlay.Start) end
        else
            if _G.RedBoxOverlay.bActive then pcall(_G.RedBoxOverlay.Stop) end
        end
    end

    if _G.ClearVisionV2Sync then pcall(_G.ClearVisionV2Sync) end
    if _G.ClearVisionV2Update then pcall(_G.ClearVisionV2Update) end
end

-- تكّة الأغراض (قنابل/سيارات/لوت/ثابت)
function _G.ESP_Tick()
    -- [FIX V3] ما نطالع ولا شي إلا داخل مباراة فعليًا
    local GS_ = _G.GameStatus
    if GS_ and type(GS_.IsInFightingStatus) == "function" then
        local okF, inF = pcall(GS_.IsInFightingStatus)
        if okF and inF == false then return end
    end
    local c = _G.ESP_CFG
    if not (c.Throwable or c.Vehicle or c.Loot or c.Static) then return end

    local pc = GetPC()
    if not pc then return end
    local localPlayer = GetLocalPlayer(pc)
    if not (localPlayer and slua and slua.isValid and slua.isValid(localPlayer)) then return end

    local MyHUD = pc.MyHUD
    if not MyHUD then return end

    local allCharacters = nil
    pcall(function() allCharacters = Game:GetAllPlayerPawns() end)
    allCharacters = allCharacters or {}

    if c.Throwable and _G.ESP_DrawThrowable then
        pcall(_G.ESP_DrawThrowable, localPlayer, MyHUD)
    end
    if c.Vehicle and _G.ESP_DrawVehicle then
        pcall(_G.ESP_DrawVehicle, localPlayer, MyHUD)
    end
    if c.Loot and _G.ESP_DrawLoot then
        pcall(_G.ESP_DrawLoot, localPlayer, MyHUD)
    end
    if c.Static and _G.ESP_DrawStatic then
        pcall(_G.ESP_DrawStatic, localPlayer, MyHUD, pc, allCharacters)
    end
    _G.ESP_RT.Ticked = (_G.ESP_RT.Ticked or 0) + 1
end

local function AttachTimers()
    local pc = GetPC()
    if not pc or not pc.AddGameTimer then return false end
    if _G.ESP_RT.HookPC == pc then return true end
    local ok = pcall(function()
        pc:AddGameTimer(0.2, true, function()
            if _G.ESP_RT.Started then pcall(_G.ESP_Tick) end
        end)
    end)
    if ok then _G.ESP_RT.HookPC = pc else _G.ESP_RT.HookPC = nil end
    return ok
end

-- إعادة محاولة مستمرة: ما بوقف لحد ما يمسك الـ PC (يفيد إذا حمّلنا بالساحة/اللوبي)
local function ScheduleAttachRetry()
    if _G.ESP_RT.Retrying then return end
    _G.ESP_RT.Retrying = true

    local tries = 0
    local step
    step = function()
        tries = tries + 1
        if not _G.ESP_RT.Started then _G.ESP_RT.Retrying = false return end
        if AttachTimers() then _G.ESP_RT.Retrying = false return end
        if tries >= 90 then _G.ESP_RT.Retrying = false return end

        local scheduled = false
        pcall(function()
            local t = require("timer")
            if t and t.SetGameTimer then
                t.SetGameTimer(3.0, false, step)
                scheduled = true
            end
        end)
        if not scheduled then
            local tk = _G.Jooxs_TICKER or _G._ticker
            if not tk then pcall(function() tk = require("common.time_ticker") end) end
            if type(tk) == "table" and tk.AddTimerOnce then
                pcall(function() tk.AddTimerOnce(3.0, step) end)
                scheduled = true
            end
        end
        if not scheduled then _G.ESP_RT.Retrying = false end
    end

    step()
end

function _G.ESP_Start()
    _G.ESP_RT.Started = true
    _G.ESP_Sync()
    if not AttachTimers() then ScheduleAttachRetry() end
end

function _G.ESP_Stop()
    _G.ESP_RT.Started = false
    if _G.PlayerMapMarker and _G.PlayerMapMarker.Stop then pcall(_G.PlayerMapMarker.Stop) end
    if _G.ESP and _G.ESP.Stop then pcall(_G.ESP.Stop) end
    if _G.RedBoxOverlay and _G.RedBoxOverlay.Stop then pcall(_G.RedBoxOverlay.Stop) end
    if _G.ClearVisionV2Stop then pcall(_G.ClearVisionV2Stop) end
end

-- نقطة الدخول الوحيدة
function _G.ESP_Init()
    _G.ESP_Apply()
    _G.ESP_Sync()
    _G.ESP_Start()
end

-- كي-هاندلر جاهز لأي واجهة (تمرّر له اسم المفتاح والحالة)
function _G.ESP_HandleKey(key, state)
    if key == nil then return false end
    if _G.ESP_CFG[key] ~= nil then
        _G.ESP_Set(key, state)
        _G.ESP_Sync()
        return true
    end
    return false
end

-- ================== AIMBOT :: aimbot_config.lua ==================
--[[============================================================
  AIMBOT PACK  |  aimbot_config.lua
  طبقة الإعدادات: المصدر الوحيد للحقيقة.
  كل ملفات الحزمة بتقرأ من GTLModConfig / GTLModState.CustomTextData
  لأن الكود المقتلع (حرفيًا من السورس الأصلي) بيقرأ من هالأسماء.
  ============================================================]]--

_G.GTLModConfig = type(_G.GTLModConfig) == "table" and _G.GTLModConfig or {}
_G.GTLModState  = type(_G.GTLModState)  == "table" and _G.GTLModState  or {}

local cfg = _G.GTLModConfig

-- ===== مفاتيح التشغيل (on/off) =====
local AIMBOT_SWITCHES = {
    -- Aim Assist (سلاح/AutoAimingConfig)
    CustomAimbot      = false,   -- أوتو-إيم بعيد (OuterRange)
    CustomAimbotClose = false,   -- أوتو-إيم قريب (InnerRange)
    Crosshair         = false,   -- تصفير انتشار الرصاص

    -- TOUCH AIMBOT (V2)
    AimTouchEnable          = false,
    AimTouchHipfire         = false,
    AimTouchHipIgKnock      = true,
    AimTouchHipIgBot        = true,
    AimTouchHipVisCheck     = true,
    AimTouchSG              = false,
    AimTouchSGAutoFire      = false,
    AimTouchSGIgKnock       = true,
    AimTouchSGIgBot         = true,
    AimTouchSGVisCheck      = true,
    AimTouchScopeAll        = false,
    AimTouchScopeIgKnock    = true,
    AimTouchScopeIgBot      = true,
    AimTouchScopeVisCheck   = true,
    AimTouchScopeSniper     = false,
    AimTouchSniperIgKnock   = true,
    AimTouchSniperIgBot     = false,
    AimTouchSniperVisCheck  = true,

    -- AIMBOT PRO
    AimProEnable            = true,
    AimProHipfire           = true,
    AimProScopeAll          = true,
    AimProScopeSniper       = true,
    AimProSG                = false,
    AimProMortar            = false,
    AimProHipVisCheck       = true,
    AimProScopeVisCheck     = true,
    AimProSniperVisCheck    = true,
    AimProSGVisCheck        = true,
    AimProHipIgKnock        = true,
    AimProScopeIgKnock      = true,
    AimProSniperIgKnock     = true,
    AimProSGIgKnock         = true,
    AimProHipIgBot          = false,
    AimProScopeIgBot        = false,
    AimProSniperIgBot       = false,
    AimProSGIgBot           = false,
}

for k, v in pairs(AIMBOT_SWITCHES) do
    if cfg[k] == nil then cfg[k] = v end
end

-- ===== قيم التظبيط (CustomTextData) =====
if type(_G.GTLModState.CustomTextData) ~= "table" then
    _G.GTLModState.CustomTextData = {}
end

local AIMBOT_TUNING = {
    -- Aim Assist
    OuterSpeed = 10, InnerSpeed = 10, OuterRecoil = 0,

    -- TOUCH AIMBOT
    AimTouchHipPrio  = 1,  AimTouchHipBone  = 1,  AimTouchHipCond  = 1,
    AimTouchHipSpeed = 58, AimTouchHipFOV   = 20, AimTouchHipDist  = 50,

    AimTouchSGPrio   = 1,  AimTouchSGBone   = 1,  AimTouchSGCond   = 1,
    AimTouchSGSpeed  = 80, AimTouchSGFOV    = 40, AimTouchSGDist   = 30,

    AimTouchScopePrio   = 1, AimTouchScopeBone   = 1, AimTouchScopeCond   = 1,
    AimTouchScopeSpeed  = 65, AimTouchScopeFOV   = 20, AimTouchScopeDist  = 200,
    AimTouchScopePred   = 1, AimTouchScopeRecoil = 4,

    AimTouchSniperPrio  = 1, AimTouchSniperBone  = 1, AimTouchSniperCond  = 2,
    AimTouchSniperSpeed = 30, AimTouchSniperFOV  = 20, AimTouchSniperDist = 400,
    AimTouchSniperPred  = 1,

    -- AIMBOT PRO
    AimProHipPrio      = 1, AimProHipBone      = 1, AimProHipSpeed     = 100,
    AimProHipFOV       = 30, AimProHipDist     = 100, AimProHipPred    = 0,

    AimProSGPrio      = 1, AimProSGBone      = 2, AimProSGSpeed      = 100,
    AimProSGFOV       = 40, AimProSGDist     = 30, AimProSGPred     = 0,

    AimProScopePrio  = 1, AimProScopeBone  = 2, AimProScopeSpeed  = 100,
    AimProScopeFOV   = 30, AimProScopeDist = 200, AimProScopePred = 0,

    AimProSniperPrio  = 1, AimProSniperBone  = 1, AimProSniperSpeed  = 100,
    AimProSniperFOV   = 20, AimProSniperDist = 400, AimProSniperPred = 0,

    AimProMortarBone = 2, AimProMortarFOV = 360, AimProMortarPred = 0,
}

local st = _G.GTLModState.CustomTextData
for k, v in pairs(AIMBOT_TUNING) do
    if st[k] == nil then st[k] = v end
end

-- ===== API مختصر للكونفيگ =====
function _G.AIMBOT_Set(key, value)
    if type(key) ~= "string" then return false end
    if _G.GTLModConfig[key] ~= nil then
        _G.GTLModConfig[key] = value
        return true
    end
    if _G.GTLModState.CustomTextData[key] ~= nil then
        _G.GTLModState.CustomTextData[key] = value
        return true
    end
    return false
end

function _G.AIMBOT_Get(key)
    if _G.GTLModConfig[key] ~= nil then return _G.GTLModConfig[key] end
    return _G.GTLModState.CustomTextData[key]
end

-- يزامن الحالة مع أي نظام إعدادات خارجي (سكين/كونفيگ تاني) إذا موجود
function _G.AIMBOT_Sync()
    pcall(function()
        if type(_G.SaveModSettings) == "function" then _G.SaveModSettings() end
    end)
    return true
end

-- ================== AIMBOT :: aimbot_core.lua ==================
--[[============================================================
  AIMBOT PACK  |  aimbot_core.lua
  قلب الـ TOUCH AIMBOT:  GetEnemyTargetsFromActors + AimTouch
  مقتلع حرفيًا من السورس الأصلي بلا أي تعديل.
  ============================================================]]--

local function Valid(o)
    if not o then return false end
    local ok, value = pcall(function() return slua.isValid(o) end)
    return ok and value == true
end

-- AIMBOT V2 SYSTEM
_G.GetEnemyTargetsFromActors = function(radius)
    local result = {}
    local player = GameplayData.GetPlayerCharacter()

    if not slua.isValid(player) then
        return result
    end

    local allCharacters = {}
    if GameplayData.GetAllPlayerCharacters then
        allCharacters = GameplayData.GetAllPlayerCharacters()
    elseif GameplayData.GameCharacters then
        for _, char in pairs(GameplayData.GameCharacters) do table.insert(allCharacters, char) end
    end

    local myTeam = player:GetTeamID()

    for _, actor in pairs(allCharacters) do
        if slua.isValid(actor) and actor ~= player and actor.GetTeamID and actor:IsAlive() then
            if actor:GetTeamID() ~= myTeam then
                local dist = player:GetDistanceTo(actor)
                if dist <= radius then
                    table.insert(result, actor)
                end
            end
        end
    end
    return result
end

_G.AimTouch = function()
    pcall(function()
        if not _G.GTLModConfig.AimTouchEnable then return end

        local player = GameplayData.GetPlayerCharacter()
        if not slua.isValid(player) then return end

        local pc = player:GetPlayerControllerSafety()
        if not slua.isValid(pc) then return end

        local isFiring = player.bIsWeaponFiring
        local isADS = player.bIsGunADS

        local weapon = player.WeaponManagerComponent and player.WeaponManagerComponent.CurrentWeaponReplicated
        if not weapon and type(player.GetCurrentShootWeapon) == "function" then
            weapon = player:GetCurrentShootWeapon()
        end

        local isShotgun = false
        local isSniper = false
        local currentAmmo = 1

        if slua.isValid(weapon) then
            local wID = type(weapon.GetWeaponID) == "function" and weapon:GetWeaponID() or 0
            local wName = type(weapon.GetWeaponName) == "function" and weapon:GetWeaponName() or ""

            if (wID >= 1030000 and wID < 1040000) or wName:find("S686") or wName:find("S1897") or wName:find("S12") or wName:find("DBS") or wName:find("M1014") then
                isShotgun = true
            end

            if wName:find("Kar98") or wName:find("M24") or wName:find("AWM") or wName:find("Mosin") or wName:find("Win94") or wName:find("AMR") or wName:find("SKS") or wName:find("SLR") or wName:find("Mini") or wName:find("Mk14") or wName:find("QBU") or wName:find("Mk12") or wName:find("VSS") then
                isSniper = true
            end

            if type(weapon.GetCurrentAmmo) == "function" then
                currentAmmo = weapon:GetCurrentAmmo()
            elseif weapon.ShootWeaponComponent and type(weapon.ShootWeaponComponent.GetCurrentAmmo) == "function" then
                currentAmmo = weapon.ShootWeaponComponent:GetCurrentAmmo()
            elseif weapon.CurrentAmmo ~= nil then
                currentAmmo = weapon.CurrentAmmo
            end
        end

        if _G.GTLModState.IsAutoFiring then
            pcall(function()
                player.bIsWeaponFiring = false
                if type(player.SetIsWeaponFiring) == "function" then player:SetIsWeaponFiring(false) end
                if slua.isValid(pc) and type(pc.SetIsWeaponFiring) == "function" then pc:SetIsWeaponFiring(false) end
                local wepMgr = player.WeaponManagerComponent
                if slua.isValid(wepMgr) then wepMgr.bIsWeaponFiring = false end
            end)
            _G.GTLModState.IsAutoFiring = false
        end

        if isShotgun and currentAmmo <= 0 then
            return
        end

        local cond = 2
        local prioMode = 1
        local boneIdx = 1
        local speedVal = 50
        local fovVal = 30
        local maxDistMeters = 50
        local useVisCheck = false
        local igKnock = false
        local igBot = false

        local predVal = 0
        local recoilCompVal = 0

        if isShotgun and _G.GTLModConfig.AimTouchSG then
            cond = _G.GTLModState.CustomTextData.AimTouchSGCond or 1
            if _G.GTLModConfig.AimTouchSGAutoFire then cond = 2 end
            if cond == 1 and not isFiring then return end
            prioMode = _G.GTLModState.CustomTextData.AimTouchSGPrio or 1
            boneIdx = _G.GTLModState.CustomTextData.AimTouchSGBone or 2
            speedVal = _G.GTLModState.CustomTextData.AimTouchSGSpeed or 80
            fovVal = _G.GTLModState.CustomTextData.AimTouchSGFOV or 40
            maxDistMeters = _G.GTLModState.CustomTextData.AimTouchSGDist or 30
            useVisCheck = _G.GTLModConfig.AimTouchSGVisCheck
            igKnock = _G.GTLModConfig.AimTouchSGIgKnock
            igBot = _G.GTLModConfig.AimTouchSGIgBot

        elseif isADS then
            if isSniper and _G.GTLModConfig.AimTouchScopeSniper then
                cond = _G.GTLModState.CustomTextData.AimTouchSniperCond or 2
                if cond == 1 and not isFiring then return end
                prioMode = _G.GTLModState.CustomTextData.AimTouchSniperPrio or 1
                boneIdx = _G.GTLModState.CustomTextData.AimTouchSniperBone or 1
                speedVal = _G.GTLModState.CustomTextData.AimTouchSniperSpeed or 30
                fovVal = _G.GTLModState.CustomTextData.AimTouchSniperFOV or 20
                maxDistMeters = _G.GTLModState.CustomTextData.AimTouchSniperDist or 400
                useVisCheck = _G.GTLModConfig.AimTouchSniperVisCheck
                igKnock = _G.GTLModConfig.AimTouchSniperIgKnock
                igBot = _G.GTLModConfig.AimTouchSniperIgBot
                predVal = _G.GTLModState.CustomTextData.AimTouchSniperPred or 0
            elseif _G.GTLModConfig.AimTouchScopeAll then
                cond = _G.GTLModState.CustomTextData.AimTouchScopeCond or 1
                if cond == 1 and not isFiring then return end
                prioMode = _G.GTLModState.CustomTextData.AimTouchScopePrio or 1
                boneIdx = _G.GTLModState.CustomTextData.AimTouchScopeBone or 2
                speedVal = _G.GTLModState.CustomTextData.AimTouchScopeSpeed or 40
                fovVal = _G.GTLModState.CustomTextData.AimTouchScopeFOV or 20
                maxDistMeters = _G.GTLModState.CustomTextData.AimTouchScopeDist or 300
                useVisCheck = _G.GTLModConfig.AimTouchScopeVisCheck
                igKnock = _G.GTLModConfig.AimTouchScopeIgKnock
                igBot = _G.GTLModConfig.AimTouchScopeIgBot
                predVal = _G.GTLModState.CustomTextData.AimTouchScopePred or 0
                recoilCompVal = _G.GTLModState.CustomTextData.AimTouchScopeRecoil or 0
            else
                return
            end
        else
            if not _G.GTLModConfig.AimTouchHipfire then return end
            cond = _G.GTLModState.CustomTextData.AimTouchHipCond or 1
            if cond == 1 and not isFiring then return end
            prioMode = _G.GTLModState.CustomTextData.AimTouchHipPrio or 1
            boneIdx = _G.GTLModState.CustomTextData.AimTouchHipBone or 1
            speedVal = _G.GTLModState.CustomTextData.AimTouchHipSpeed or 50
            fovVal = _G.GTLModState.CustomTextData.AimTouchHipFOV or 30
            maxDistMeters = _G.GTLModState.CustomTextData.AimTouchHipDist or 250
            useVisCheck = _G.GTLModConfig.AimTouchHipVisCheck
            igKnock = _G.GTLModConfig.AimTouchHipIgKnock
            igBot = _G.GTLModConfig.AimTouchHipIgBot
        end

        local currentMaxDist = maxDistMeters * 100

        local enemies = _G.GetEnemyTargetsFromActors(currentMaxDist)
        if not enemies or #enemies == 0 then return end

        local FVector2D = import("Vector2D")
        local UGameplayStatics = import("GameplayStatics")
        local KismetMathLibrary = import("KismetMathLibrary")

        local camManager = UGameplayStatics.GetPlayerCameraManager(pc, 0)
        if not slua.isValid(camManager) then return end

        local camLoc = camManager:GetCameraLocation()
        if not camLoc then return end

        local ui_util = require("client.common.ui_util")
        if not ui_util then return end

        local viewportSize = ui_util.GetViewportSize()
        if not viewportSize then return end

        local centerX = viewportSize.X * 0.5
        local centerY = viewportSize.Y * 0.5

        local FOV_RADIUS = (fovVal / 100.0) * (viewportSize.X / 2.0)

        local bestTarget = nil
        local bestScore = 99999999

        local selBoneName = "head"
        if boneIdx == 1 then selBoneName = "head"
        elseif boneIdx == 2 then selBoneName = "spine_03"
        elseif boneIdx == 3 then selBoneName = "spine_01"
        elseif boneIdx == 4 then selBoneName = "pelvis" end

        local function __evalTarget(target)

            if not slua.isValid(target) then return nil end

            pcall(function()
                if slua.isValid(target.Mesh) then
                    target.Mesh.MeshComponentUpdateFlag = 0
                end
            end)

            if igKnock and target.HealthStatus == 1 then return nil end

            if igBot then
                local tIsBot = false
                if target.bIsAI == true or target.IsAI == true then tIsBot = true end
                local pState = target.PlayerState
                if slua.isValid(pState) and (pState.bIsABot or pState.bIsBot) then tIsBot = true end
                if tIsBot then return nil end
            end

            if useVisCheck then
                local curTime = os.clock()
                local tId = type(target.GetUniqueID) == "function" and target:GetUniqueID() or tostring(target)
                _G.AimTouchVisCache = _G.AimTouchVisCache or {}
                if not _G.AimTouchVisCache[tId] or (curTime - _G.AimTouchVisCache[tId].time) > 0.2 then
                    local isHidden = true
                    pcall(function() if pc:LineOfSightTo(target) then isHidden = false end end)
                    _G.AimTouchVisCache[tId] = { hidden = isHidden, time = curTime }
                end
                if _G.AimTouchVisCache[tId].hidden then return nil end
            end

            local tPos = target:GetBonePos(selBoneName, {X=0, Y=0, Z=0})
            if not tPos or (tPos.X == 0 and tPos.Y == 0 and tPos.Z == 0) then
                if type(target.GetSocketLocation) == "function" then
                    tPos = target:GetSocketLocation(selBoneName)
                end
            end
            if not tPos or (tPos.X == 0 and tPos.Y == 0 and tPos.Z == 0) then
                if type(target.K2_GetActorLocation) == "function" then
                    tPos = target:K2_GetActorLocation()
                    if tPos then
                        if boneIdx == 1 then tPos.Z = tPos.Z + 70
                        elseif boneIdx == 2 then tPos.Z = tPos.Z + 40
                        elseif boneIdx == 3 then tPos.Z = tPos.Z + 20 end
                    end
                end
            end
            if not tPos or (tPos.X == 0 and tPos.Y == 0 and tPos.Z == 0) then return nil end

            local screen = FVector2D()
            local success = pc:ProjectWorldLocationToScreen(tPos, screen, false)
            if not success or screen.X <= 0 or screen.Y <= 0 then return nil end

            local dx = screen.X - centerX
            local dy = screen.Y - centerY
            local distScreen = math.sqrt(dx*dx + dy*dy)

            if distScreen > FOV_RADIUS then return nil end

            local currentScore = distScreen
            if prioMode == 2 then currentScore = player:GetDistanceTo(target)
            elseif prioMode == 3 then currentScore = target.Health or 100
            elseif prioMode == 4 then
                local hp = target.Health or 100
                local maxhp = target.HealthMax or 100
                if maxhp <= 0 then maxhp = 100 end
                currentScore = hp / maxhp
            end

            return currentScore
        end

        for i, target in ipairs(enemies) do
            local score = __evalTarget(target)
            if score ~= nil and score < bestScore then
                bestScore = score
                bestTarget = target
            end
        end

        if not slua.isValid(bestTarget) then return end

        local finalBonePos = bestTarget:GetBonePos(selBoneName, {X=0, Y=0, Z=0})
        if not finalBonePos or (finalBonePos.X == 0 and finalBonePos.Y == 0 and finalBonePos.Z == 0) then
            if type(bestTarget.GetSocketLocation) == "function" then
                finalBonePos = bestTarget:GetSocketLocation(selBoneName)
            end
        end
        if not finalBonePos or (finalBonePos.X == 0 and finalBonePos.Y == 0 and finalBonePos.Z == 0) then
            if type(bestTarget.K2_GetActorLocation) == "function" then
                finalBonePos = bestTarget:K2_GetActorLocation()
                if finalBonePos then
                    if boneIdx == 1 then finalBonePos.Z = finalBonePos.Z + 70
                    elseif boneIdx == 2 then finalBonePos.Z = finalBonePos.Z + 40
                    elseif boneIdx == 3 then finalBonePos.Z = finalBonePos.Z + 20 end
                end
            end
        end
        if not finalBonePos or (finalBonePos.X == 0 and finalBonePos.Y == 0 and finalBonePos.Z == 0) then return end

        if predVal > 0 then
            pcall(function()
                local tVelocity = nil
                if type(bestTarget.GetVelocity) == "function" then
                    tVelocity = bestTarget:GetVelocity()
                end

                if tVelocity and (tVelocity.X ~= 0 or tVelocity.Y ~= 0) then
                    local distToEnemy = player:GetDistanceTo(bestTarget) / 100.0
                    local ToF = (distToEnemy / 800.0) * (predVal / 50.0)
                    finalBonePos.X = finalBonePos.X + (tVelocity.X * ToF)
                    finalBonePos.Y = finalBonePos.Y + (tVelocity.Y * ToF)
                end
            end)
        end

        local rot = KismetMathLibrary.FindLookAtRotation(camLoc, finalBonePos)
        if not rot then return end

        local currentRot = pc:GetControlRotation()
        if not currentRot then return end

        local deltaYaw = rot.Yaw - currentRot.Yaw
        local deltaPitch = rot.Pitch - currentRot.Pitch

        if isADS then
            local camRot = nil
            if type(camManager.GetCameraRotation) == "function" then
                camRot = camManager:GetCameraRotation()
            end
            if camRot then
                deltaYaw = deltaYaw - (camRot.Yaw - currentRot.Yaw)
                deltaPitch = deltaPitch - (camRot.Pitch - currentRot.Pitch)
            end
        end

        if deltaYaw > 180 then deltaYaw = deltaYaw - 360 end
        if deltaYaw < -180 then deltaYaw = deltaYaw + 360 end
        if deltaPitch > 180 then deltaPitch = deltaPitch - 360 end
        if deltaPitch < -180 then deltaPitch = deltaPitch + 360 end

        local smoothFactor = 0.0
        if speedVal >= 100 then
            smoothFactor = 1.0
        else
            smoothFactor = (speedVal / 100.0) * 0.3
            if smoothFactor < 0.01 then smoothFactor = 0.01 end
        end

        local finalPitch = currentRot.Pitch + (deltaPitch * smoothFactor)
        local finalYaw = currentRot.Yaw + (deltaYaw * smoothFactor)

        if recoilCompVal > 0 and isFiring then
            local pullDownForce = (recoilCompVal / 50.0) * 1.5
            finalPitch = finalPitch - pullDownForce
        end

        local finalRot = { Pitch = finalPitch, Yaw = finalYaw, Roll = 0 }
        pc:SetControlRotation(finalRot, "AimTouch")

        if isShotgun and _G.GTLModConfig.AimTouchSGAutoFire then
            pcall(function()
                local distToTarget = player:GetDistanceTo(bestTarget) / 100
                if distToTarget <= maxDistMeters then
                    player.bIsWeaponFiring = true
                    if type(player.SetIsWeaponFiring) == "function" then player:SetIsWeaponFiring(true) end
                    if slua.isValid(pc) and type(pc.SetIsWeaponFiring) == "function" then pc:SetIsWeaponFiring(true) end
                    local wepMgr = player.WeaponManagerComponent
                    if slua.isValid(wepMgr) then wepMgr.bIsWeaponFiring = true end

                    local currentWep = player:GetCurrentWeapon()
                    if slua.isValid(currentWep) and type(currentWep.StartFire) == "function" then
                        currentWep:StartFire()
                    end
                    _G.GTLModState.IsAutoFiring = true
                end
            end)
        end

    end)
end

-- ================== AIMBOT :: aimbot_pro.lua ==================
--[[============================================================
  AIMBOT PACK  |  aimbot_pro.lua
  AIMBOT PRO:  _G.AimTouchPro
  مقتلع حرفيًا من السورس الأصلي بلا أي تعديل.
  ============================================================]]--

local function Valid(o)
    if not o then return false end
    local ok, value = pcall(function() return slua.isValid(o) end)
    return ok and value == true
end

-- =====================================================================
-- AIMBOT PRO  (AimTouch ONLY)   |   added for @J_O_7_3
-- Independent touch-aimbot with its own menu section + own loop hook.
-- Uses strong smoothing, FOV-limited target picking, prediction,
-- visibility cache, mortar / shotgun / sniper / hipfire branches.
-- =====================================================================
do
    local function AimProVal(key, dflt)
        local st = _G.GTLModState and _G.GTLModState.CustomTextData
        if type(st) == "table" then
            local v = st[key]
            if v ~= nil then return v end
        end
        return dflt
    end

    local function AimProClamp(v, dflt, mn, mx)
        v = tonumber(v) or dflt
        if v < mn then v = mn end
        if v > mx then v = mx end
        return v
    end

    local function AimProBone(idx)
        if idx == 2 then return "spine_03" end
        if idx == 3 then return "spine_01" end
        if idx == 4 then return "pelvis" end
        return "head"
    end

    local function AimProBoneZ(idx)
        if idx == 2 then return 40 end
        if idx == 3 then return 20 end
        if idx == 4 then return -20 end
        return 70
    end

    local function AimProBoneIdx(v)
        v = tonumber(v) or 1
        v = math.floor(v)
        if v < 1 then v = 1 end
        if v > 4 then v = 4 end
        return v
    end

    _G.AimTouchPro = function()
        local ok, err = pcall(function()
            local cfg = _G.GTLModConfig
            if not cfg or not cfg.AimProEnable then return end
            if not (slua and slua.isValid) then return end

            local player = GameplayData.GetPlayerCharacter()
            if not slua.isValid(player) then return end

            local pc = player:GetPlayerControllerSafety()
            if not slua.isValid(pc) then return end

            local isFiring = player.bIsWeaponFiring
            local isADS = player.bIsGunADS
            if not isFiring then return end

            local weapon = player.WeaponManagerComponent and player.WeaponManagerComponent.CurrentWeaponReplicated
            if not weapon and type(player.GetCurrentShootWeapon) == "function" then
                weapon = player:GetCurrentShootWeapon()
            end

            local wValid = false
            pcall(function() wValid = (weapon ~= nil) and (slua.isValid(weapon) == true) end)

            local isShotgun, isSniper, isMortar = false, false, false
            local currentAmmo = 1

            if wValid then
                local wID = 0
                pcall(function()
                    if type(weapon.GetWeaponID) == "function" then wID = weapon:GetWeaponID() or 0 end
                end)
                local wName = ""
                pcall(function()
                    if type(weapon.GetWeaponName) == "function" then wName = weapon:GetWeaponName() or "" end
                end)
                if type(wName) ~= "string" then wName = "" end
                local wLower = string.lower(wName)

                if (wID >= 1030000 and wID < 1040000)
                    or string.find(wName, "S686", 1, true)
                    or string.find(wName, "S1897", 1, true)
                    or string.find(wName, "S12", 1, true)
                    or string.find(wName, "DBS", 1, true)
                    or string.find(wName, "M1014", 1, true) then
                    isShotgun = true
                end

                if string.find(wName, "Kar98", 1, true) or string.find(wName, "M24", 1, true)
                    or string.find(wName, "AWM", 1, true) or string.find(wName, "Mosin", 1, true)
                    or string.find(wName, "Win94", 1, true) or string.find(wName, "AMR", 1, true)
                    or string.find(wName, "SKS", 1, true) or string.find(wName, "SLR", 1, true)
                    or string.find(wName, "Mini", 1, true) or string.find(wName, "Mk14", 1, true)
                    or string.find(wName, "QBU", 1, true) or string.find(wName, "Mk12", 1, true)
                    or string.find(wName, "VSS", 1, true) then
                    isSniper = true
                end

                if string.find(wLower, "mortar", 1, true) then isMortar = true end

                pcall(function()
                    if type(weapon.GetCurrentAmmo) == "function" then
                        currentAmmo = weapon:GetCurrentAmmo() or 1
                    elseif weapon.ShootWeaponComponent and type(weapon.ShootWeaponComponent.GetCurrentAmmo) == "function" then
                        currentAmmo = weapon.ShootWeaponComponent:GetCurrentAmmo() or 1
                    elseif weapon.CurrentAmmo ~= nil then
                        currentAmmo = weapon.CurrentAmmo
                    end
                end)
            end

            if isShotgun and (tonumber(currentAmmo) or 0) <= 0 then return end

            local prioMode, boneIdx = 1, 1
            local speedVal, fovVal, maxDistMeters = 100, 30, 100
            local useVisCheck, igKnock, igBot, predVal = false, false, false, 0
            local mortarPlaced = false

            if wValid then
                pcall(function() mortarPlaced = (weapon.MortarState == 2) end)
            end

            if isMortar and cfg.AimProMortar then
                if not mortarPlaced then return end
                prioMode = 1
                boneIdx = AimProBoneIdx(AimProVal("AimProMortarBone", 2))
                speedVal = 100
                fovVal = AimProClamp(AimProVal("AimProMortarFOV", 360), 360, 1, 1000)
                maxDistMeters = 2000
                predVal = AimProClamp(AimProVal("AimProMortarPred", 0), 0, 0, 100)

            elseif isShotgun and cfg.AimProSG then
                prioMode = AimProClamp(AimProVal("AimProSGPrio", 1), 1, 1, 4)
                boneIdx = AimProBoneIdx(AimProVal("AimProSGBone", 2))
                speedVal = AimProClamp(AimProVal("AimProSGSpeed", 100), 100, 1, 120)
                fovVal = AimProClamp(AimProVal("AimProSGFOV", 40), 40, 1, 100)
                maxDistMeters = AimProClamp(AimProVal("AimProSGDist", 30), 30, 1, 200)
                useVisCheck = cfg.AimProSGVisCheck and true or false
                igKnock = cfg.AimProSGIgKnock and true or false
                igBot = cfg.AimProSGIgBot and true or false

            elseif isADS then
                if isSniper and cfg.AimProScopeSniper then
                    prioMode = AimProClamp(AimProVal("AimProSniperPrio", 1), 1, 1, 4)
                    boneIdx = AimProBoneIdx(AimProVal("AimProSniperBone", 1))
                    speedVal = AimProClamp(AimProVal("AimProSniperSpeed", 100), 100, 1, 120)
                    fovVal = AimProClamp(AimProVal("AimProSniperFOV", 20), 20, 1, 100)
                    maxDistMeters = AimProClamp(AimProVal("AimProSniperDist", 400), 400, 1, 1000)
                    useVisCheck = cfg.AimProSniperVisCheck and true or false
                    igKnock = cfg.AimProSniperIgKnock and true or false
                    igBot = cfg.AimProSniperIgBot and true or false
                    predVal = AimProClamp(AimProVal("AimProSniperPred", 0), 0, 0, 100)
                elseif cfg.AimProScopeAll then
                    prioMode = AimProClamp(AimProVal("AimProScopePrio", 1), 1, 1, 4)
                    boneIdx = AimProBoneIdx(AimProVal("AimProScopeBone", 2))
                    speedVal = AimProClamp(AimProVal("AimProScopeSpeed", 100), 100, 1, 120)
                    fovVal = AimProClamp(AimProVal("AimProScopeFOV", 30), 30, 1, 100)
                    maxDistMeters = AimProClamp(AimProVal("AimProScopeDist", 200), 200, 1, 1000)
                    useVisCheck = cfg.AimProScopeVisCheck and true or false
                    igKnock = cfg.AimProScopeIgKnock and true or false
                    igBot = cfg.AimProScopeIgBot and true or false
                    predVal = AimProClamp(AimProVal("AimProScopePred", 0), 0, 0, 100)
                else
                    return
                end
            else
                if not cfg.AimProHipfire then return end
                prioMode = AimProClamp(AimProVal("AimProHipPrio", 1), 1, 1, 4)
                boneIdx = AimProBoneIdx(AimProVal("AimProHipBone", 1))
                speedVal = AimProClamp(AimProVal("AimProHipSpeed", 100), 100, 1, 120)
                fovVal = AimProClamp(AimProVal("AimProHipFOV", 30), 30, 1, 100)
                maxDistMeters = AimProClamp(AimProVal("AimProHipDist", 100), 100, 1, 1000)
                useVisCheck = cfg.AimProHipVisCheck and true or false
                igKnock = cfg.AimProHipIgKnock and true or false
                igBot = cfg.AimProHipIgBot and true or false
                predVal = AimProClamp(AimProVal("AimProHipPred", 0), 0, 0, 100)
            end

            local enemies = _G.GetEnemyTargetsFromActors(maxDistMeters * 100)
            if not enemies or #enemies == 0 then return end

            local FVector2D = import("Vector2D")
            local UGameplayStatics = import("GameplayStatics")
            local KismetMathLibrary = import("KismetMathLibrary")
            if not FVector2D or not UGameplayStatics or not KismetMathLibrary then return end

            local camManager = UGameplayStatics.GetPlayerCameraManager(pc, 0)
            if not slua.isValid(camManager) then return end

            local camLoc = camManager:GetCameraLocation()
            if not camLoc then return end

            local vpX, vpY = nil, nil
            pcall(function()
                local ui_util = require("client.common.ui_util")
                local vs = ui_util and ui_util.GetViewportSize and ui_util.GetViewportSize()
                if vs then vpX, vpY = vs.X, vs.Y end
            end)
            if not vpX or vpX <= 0 or not vpY or vpY <= 0 then
                pcall(function()
                    local WLL = import("WidgetLayoutLibrary")
                    local vs = WLL.GetViewportSize(pc)
                    if vs then vpX, vpY = vs.X, vs.Y end
                end)
            end
            if not vpX or vpX <= 0 or not vpY or vpY <= 0 then return end

            local centerX = vpX * 0.5
            local centerY = vpY * 0.5
            local FOV_RADIUS = (fovVal / 100.0) * (vpX / 2.0)

            local selBoneName = AimProBone(boneIdx)
            local now = os.clock()

            local visCache = _G.AimProVisCache
            if type(visCache) ~= "table" then
                visCache = {}
                _G.AimProVisCache = visCache
            end

            local function ScoreTarget(target)
                if igKnock and target.HealthStatus == 1 then return nil end

                if igBot then
                    local tIsBot = false
                    if target.bIsAI == true or target.IsAI == true then tIsBot = true end
                    local pState = target.PlayerState
                    if slua.isValid(pState) and (pState.bIsABot or pState.bIsBot) then tIsBot = true end
                    if tIsBot then return nil end
                end

                if useVisCheck then
                    local tId = nil
                    pcall(function()
                        tId = (type(target.GetUniqueID) == "function") and target:GetUniqueID() or tostring(target)
                    end)
                    if tId == nil then tId = tostring(target) end
                    local entry = visCache[tId]
                    if type(entry) ~= "table" or (now - (entry.time or 0)) > 0.2 or now < (entry.time or 0) then
                        local isHidden = true
                        pcall(function()
                            if pc:LineOfSightTo(target) then isHidden = false end
                        end)
                        entry = { hidden = isHidden, time = now }
                        visCache[tId] = entry
                    end
                    if entry.hidden then return nil end
                end

                local tPos = nil
                pcall(function()
                    if type(target.GetBonePos) == "function" then
                        tPos = target:GetBonePos(selBoneName, {X = 0, Y = 0, Z = 0})
                    end
                end)
                if not tPos or (tPos.X == 0 and tPos.Y == 0 and tPos.Z == 0) then
                    pcall(function()
                        if type(target.GetSocketLocation) == "function" then
                            tPos = target:GetSocketLocation(selBoneName)
                        end
                    end)
                end
                if not tPos or (tPos.X == 0 and tPos.Y == 0 and tPos.Z == 0) then
                    pcall(function()
                        if type(target.K2_GetActorLocation) == "function" then
                            tPos = target:K2_GetActorLocation()
                            if tPos then tPos.Z = tPos.Z + AimProBoneZ(boneIdx) end
                        end
                    end)
                end
                if not tPos or (tPos.X == 0 and tPos.Y == 0 and tPos.Z == 0) then return nil end

                local screen = FVector2D()
                local okP, resOk, resScreen = pcall(function()
                    return pc:ProjectWorldLocationToScreen(tPos, screen, false)
                end)
                if not okP then return nil end
                if resScreen then screen = resScreen end
                if resOk == false then return nil end
                if not screen or screen.X <= 0 or screen.Y <= 0 then return nil end

                local dx = screen.X - centerX
                local dy = screen.Y - centerY
                local distScreen = math.sqrt(dx * dx + dy * dy)
                if distScreen > FOV_RADIUS then return nil end

                local score = distScreen
                if prioMode == 2 then
                    local d = 0
                    pcall(function() d = player:GetDistanceTo(target) or 0 end)
                    score = d
                elseif prioMode == 3 then
                    score = target.Health or 100
                elseif prioMode == 4 then
                    local hp = target.Health or 100
                    local maxhp = target.HealthMax or 100
                    if maxhp <= 0 then maxhp = 100 end
                    score = hp / maxhp
                end
                return score
            end

            local bestTarget, bestScore = nil, 99999999
            for _, target in ipairs(enemies) do
                if slua.isValid(target) then
                    local sc = ScoreTarget(target)
                    if sc and sc < bestScore then
                        bestScore = sc
                        bestTarget = target
                    end
                end
            end

            local clock = os.clock()
            if not _G.AimProPruneDue or clock >= _G.AimProPruneDue then
                for key, entry in pairs(visCache) do
                    if type(entry) ~= "table" or not entry.time or clock < entry.time or (clock - entry.time) > 1 then
                        visCache[key] = nil
                    end
                end
                _G.AimProPruneDue = clock + 0.5
            end

            if not slua.isValid(bestTarget) then return end

            local finalBonePos = nil
            pcall(function()
                if type(bestTarget.GetBonePos) == "function" then
                    finalBonePos = bestTarget:GetBonePos(selBoneName, {X = 0, Y = 0, Z = 0})
                end
            end)
            if not finalBonePos or (finalBonePos.X == 0 and finalBonePos.Y == 0 and finalBonePos.Z == 0) then
                pcall(function()
                    if type(bestTarget.GetSocketLocation) == "function" then
                        finalBonePos = bestTarget:GetSocketLocation(selBoneName)
                    end
                end)
            end
            if not finalBonePos or (finalBonePos.X == 0 and finalBonePos.Y == 0 and finalBonePos.Z == 0) then
                pcall(function()
                    if type(bestTarget.K2_GetActorLocation) == "function" then
                        finalBonePos = bestTarget:K2_GetActorLocation()
                        if finalBonePos then finalBonePos.Z = finalBonePos.Z + AimProBoneZ(boneIdx) end
                    end
                end)
            end
            if not finalBonePos or (finalBonePos.X == 0 and finalBonePos.Y == 0 and finalBonePos.Z == 0) then return end

            if not isMortar and predVal > 0 then
                pcall(function()
                    local tVel = nil
                    if type(bestTarget.GetVelocity) == "function" then tVel = bestTarget:GetVelocity() end
                    if tVel and (tVel.X ~= 0 or tVel.Y ~= 0) then
                        local distToEnemy = player:GetDistanceTo(bestTarget) / 100.0
                        local ToF = (distToEnemy / 800.0) * (predVal / 50.0)
                        finalBonePos.X = finalBonePos.X + (tVel.X * ToF)
                        finalBonePos.Y = finalBonePos.Y + (tVel.Y * ToF)
                    end
                end)
            end

            if isADS and isFiring then
                pcall(function()
                    local dist = player:GetDistanceTo(bestTarget) / 100.0
                    finalBonePos.Z = finalBonePos.Z - (dist * 1.1)
                end)
            end

            local rot = KismetMathLibrary.FindLookAtRotation(camLoc, finalBonePos)
            if not rot then return end

            local currentRot = pc:GetControlRotation()
            if not currentRot then return end

            local dPitch = rot.Pitch - currentRot.Pitch
            local dYaw = rot.Yaw - currentRot.Yaw

            if isADS then
                local camRot = nil
                if type(camManager.GetCameraRotation) == "function" then
                    camRot = camManager:GetCameraRotation()
                end
                if camRot then
                    dYaw = dYaw - (camRot.Yaw - currentRot.Yaw)
                    dPitch = dPitch - (camRot.Pitch - currentRot.Pitch)
                end
            end

            if dPitch ~= dPitch or dYaw ~= dYaw then return end
            if math.abs(dPitch) == math.huge or math.abs(dYaw) == math.huge then return end

            dPitch = (dPitch + 180) % 360 - 180
            dYaw = (dYaw + 180) % 360 - 180

            local now2 = os.clock()
            local previous = _G.AimProLastClock
            local dt = 0.011
            if previous then
                dt = now2 - previous
                if dt < 0.001 then dt = 0.001 end
                if dt > 0.05 then dt = 0.05 end
            end
            _G.AimProLastClock = now2

            local normalized = (AimProClamp(speedVal, 100, 100, 120) - 100) / 20.0
            local strength = 0.02 + 0.48 * normalized * normalized
            local alpha = math.min(0.5, 1.0 - (1.0 - strength) ^ (dt / 0.011))
            local maxTurnRate = 10.0 + 35.0 * normalized

            local pitchStep = dPitch * alpha
            local yawStep = dYaw * alpha
            local stepLen = math.sqrt(pitchStep * pitchStep + yawStep * yawStep)
            local stepLimit = maxTurnRate * dt
            if stepLen > stepLimit and stepLen > 0 then
                local sc = stepLimit / stepLen
                pitchStep = pitchStep * sc
                yawStep = yawStep * sc
            end

            local out = {
                Pitch = (currentRot.Pitch + pitchStep + 180) % 360 - 180,
                Yaw = (currentRot.Yaw + yawStep + 180) % 360 - 180,
                Roll = 0
            }

            pc:SetControlRotation(out, "AimTouchPro")
        end)
        if not ok then
            _G.__AimProLastError = tostring(err)
        end
    end

    function AimProBoneIdx(v)
        v = tonumber(v) or 1
        v = math.floor(v)
        if v < 1 then v = 1 end
        if v > 4 then v = 4 end
        return v
    end
end

-- ================== AIMBOT :: aimbot_autoaim.lua ==================
--[[============================================================
  AIMBOT PACK  |  aimbot_autoaim.lua
  Aim Assist (CustomAimbot / CustomAimbotClose) + تصفير الارتداد.
  بيشتغل على AutoAimingConfig تبع السلاح الحالي + SetControlRotation.
  ============================================================]]--

local function AimAAVal(key, dflt)
    local stt = _G.GTLModState and _G.GTLModState.CustomTextData
    if type(stt) == "table" and stt[key] ~= nil then return stt[key] end
    return dflt
end

local function AimAANum(key, dflt)
    local v = tonumber(AimAAVal(key, dflt)) or dflt
    return v
end

-- يمدّ كل الحاويات يلي فيها ShootWeaponEntity (نفس منطق السورس)
local function AimAAEntities(weapon)
    local entities = {}
    if type(weapon) ~= "table" and type(weapon) ~= "userdata" then return entities end
    if weapon.ShootWeaponEntity_GEN_VARIABLE then table.insert(entities, weapon.ShootWeaponEntity_GEN_VARIABLE) end
    if weapon.ShootWeaponEntity then table.insert(entities, weapon.ShootWeaponEntity) end
    if weapon.ShootWeaponComponent and weapon.ShootWeaponComponent.ShootWeaponEntityComponent then
        table.insert(entities, weapon.ShootWeaponComponent.ShootWeaponEntityComponent)
    end
    return entities
end

-- يطبّق الـ Aim Assist على سلاح واحد
-- يعيد true إذا في شي مفعّل
function _G.AIMBOT_ApplyAutoAim(weapon)
    local cfg = _G.GTLModConfig
    if type(cfg) ~= "table" or not weapon then return false end

    local on = (cfg.CustomAimbot or cfg.CustomAimbotClose or cfg.Crosshair) and true or false
    local entities = AimAAEntities(weapon)
    if #entities == 0 then return false end

    for _, entity in ipairs(entities) do
        if on then
            if not entity.OriginalStatsCached then
                entity.OriginalStatsCached = {
                    GameDeviationFactor = entity.GameDeviationFactor,
                    RecoilKickADS       = entity.RecoilKickADS,
                }
            end

            if cfg.Crosshair then entity.GameDeviationFactor = 0.0 end

            if entity.AutoAimingConfig then
                if not entity.OriginalAutoAimCached then
                    entity.OriginalAutoAimCached = {
                        OuterSpeed = entity.AutoAimingConfig.OuterRange and entity.AutoAimingConfig.OuterRange.Speed,
                        InnerSpeed = entity.AutoAimingConfig.InnerRange and entity.AutoAimingConfig.InnerRange.Speed
                    }
                end

                if cfg.CustomAimbot then
                    local speed = AimAANum("OuterSpeed", 10)
                    local o = entity.AutoAimingConfig.OuterRange
                    if o then
                        o.Speed            = speed
                        o.SpeedRate        = 1.3
                        o.RangeRateSight   = 1.8
                        o.SpeedRateSight   = 2.2
                        o.CrouchRate       = 1.1
                        o.ProneRate        = 1.0
                        o.DyingRate        = 0.0
                    end
                    local i = entity.AutoAimingConfig.InnerRange
                    if i then
                        i.Speed            = speed
                        i.RangeRate        = 4.5
                        i.SpeedRate        = 1.3
                        i.RangeRateSight   = 1.8
                        i.SpeedRateSight   = 2.2
                        i.CrouchRate       = 1.1
                        i.ProneRate        = 1.0
                        i.DyingRate        = 0.0
                    end
                elseif cfg.CustomAimbotClose then
                    local speed = AimAANum("InnerSpeed", 10)
                    local o = entity.AutoAimingConfig.OuterRange
                    if o then
                        o.Speed     = speed
                        o.DyingRate = 0.0
                    end
                    local i = entity.AutoAimingConfig.InnerRange
                    if i then
                        i.Speed     = speed
                        i.DyingRate = 0.0
                    end
                end
            end
        else
            -- رجوع للقيم الأصلية (ما تنسى تطفي ما تعكّ السورس)
            if entity.OriginalStatsCached then
                local orig = entity.OriginalStatsCached
                entity.GameDeviationFactor = orig.GameDeviationFactor
                entity.RecoilKickADS       = orig.RecoilKickADS
            end
            if entity.AutoAimingConfig and entity.OriginalAutoAimCached then
                local o = entity.AutoAimingConfig.OuterRange
                local i = entity.AutoAimingConfig.InnerRange
                if o and entity.OriginalAutoAimCached.OuterSpeed then
                    o.Speed = entity.OriginalAutoAimCached.OuterSpeed
                end
                if i and entity.OriginalAutoAimCached.InnerSpeed then
                    i.Speed = entity.OriginalAutoAimCached.InnerSpeed
                end
            end
        end
    end
    return on
end

-- تعويض الارتداد (CustomAimbot + OuterRecoil)
-- pc = PlayerController , localPlayer = الكاراكتر
function _G.AIMBOT_RecoilTick(pc, localPlayer)
    if not pc or not localPlayer then return end
    local cfg = _G.GTLModConfig
    if type(cfg) ~= "table" then return end

    local ok = pcall(function()
        if cfg.CustomAimbot and localPlayer.bIsWeaponFiring and localPlayer.bIsGunADS then
            local stt = _G.GTLModState.CustomTextData or {}
            local outerRecoilVal = tonumber(stt.OuterRecoil) or 0
            if outerRecoilVal > 0 then
                local curTime = os.clock()

                if not _G.RecoilTargetCacheTime or (curTime - _G.RecoilTargetCacheTime) > 0.2 then
                    _G.RecoilTargetCacheTime = curTime
                    _G.HasRecoilTargetCached = false

                    local ui_util = require("client.common.ui_util")
                    if ui_util then
                        local viewportSize = ui_util.GetViewportSize()
                        if viewportSize then
                            local centerX = viewportSize.X * 0.5
                            local centerY = viewportSize.Y * 0.5
                            local FOV_RADIUS = (6 / 100.0) * (viewportSize.X / 2.0)

                            local enemies = _G.GetEnemyTargetsFromActors and _G.GetEnemyTargetsFromActors(40000) or {}
                            if enemies and #enemies > 0 then
                                local FVector2D = import("Vector2D")
                                for _, target in ipairs(enemies) do
                                    if slua.isValid(target) and target.HealthStatus ~= 1 then
                                        local tPos = type(target.K2_GetActorLocation) == "function" and target:K2_GetActorLocation() or nil
                                        if tPos then
                                            local screen = FVector2D()
                                            if pc:ProjectWorldLocationToScreen(tPos, screen, false) and screen.X > 0 and screen.Y > 0 then
                                                local dx = screen.X - centerX
                                                local dy = screen.Y - centerY
                                                if math.sqrt(dx * dx + dy * dy) <= FOV_RADIUS then
                                                    _G.HasRecoilTargetCached = true
                                                    break
                                                end
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end

                if _G.HasRecoilTargetCached then
                    local currentRot = pc:GetControlRotation()
                    if currentRot then
                        local pullDownForce = (outerRecoilVal / 50.0) * 1.5
                        currentRot.Pitch = currentRot.Pitch - pullDownForce
                        pc:SetControlRotation(currentRot, "CustomAimbotRecoil")
                    end
                end
            end
        else
            _G.HasRecoilTargetCached = false
        end
    end)

    return ok
end

-- ============== AIMBOT :: aimbot_menu_touch.lua (builder) ==============
--[[============================================================
  AIMBOT PACK  |  aimbot_menu_touch.lua
  ستاك قائمة TOUCH AIMBOT  (7 مجموعات: Crosshair / Hip / ScopeAll / SG / Sniper)
  ============================================================]]--

function _G.AIMBOT_BuildTouchStack(AliasMap)
    if type(AliasMap) ~= "table" then AliasMap = _G.AliasMap or {} end
    return {
        { Key = "ModMenu_JooxsCrossTitle", UI = AliasMap.Title, Text = "✛ SETTING CROSHAIR" },
        { Key = "ModMenu_Crosshair", UI = AliasMap.Switcher, Text = "Small Crosshair (Drop weapon and pick up if turning off)", GetFunc = function() return _G.GTLModConfig.Crosshair end, SetFunc = function(c,v) _G.GTLModConfig.Crosshair = v return true end },
            { Key = "ModMenu_JooxsAimTitle", UI = AliasMap.Title, Text = "❏ SETTING AIMBOT (NO AIM ASIST)" },
            { Key = "ModMenu_AT_Ex", UI = AliasMap.TitleSwitcher, Text = "▶ TOUCH AIMBOT", ExpandIndex = 0, GetFunc = function() return _G.GTLModConfig.AimTouchEnable end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchEnable = v return true end },
            -- HIPFIRE
             { Key = "ModMenu_AT_Hip_Ex", UI = AliasMap.TitleSwitcher, Text = "   ▶ Hipfire Aimbot", ExpandHandle = "ModMenu_AT_Ex", ExpandIndex = 0, GetFunc = function() return _G.GTLModConfig.AimTouchHipfire end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchHipfire = v return true end },
            { Key = "ModMenu_AT_Hip_IgKnock", UI = AliasMap.Switcher, Text = "      Ignore Knocked Enemies", ExpandHandle = "ModMenu_AT_Hip_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchHipIgKnock end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchHipIgKnock = v return true end },
            { Key = "ModMenu_AT_Hip_IgBot", UI = AliasMap.Switcher, Text = "      Ignore Bots", ExpandHandle = "ModMenu_AT_Hip_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchHipIgBot end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchHipIgBot = v return true end },
            { Key = "ModMenu_AT_Hip_Vis", UI = AliasMap.Switcher, Text = "      Visibility Check", ExpandHandle = "ModMenu_AT_Hip_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchHipVisCheck end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchHipVisCheck = v return true end },
            { Key = "ModMenu_AT_Hip_Prio", UI = AliasMap.Switcher, Text = "      Aim Terget", ExpandHandle = "ModMenu_AT_Hip_Ex", SwitcherText = {"Crosshair","Distance","HP","HP%"}, SwitcherValue = {1,2,3,4}, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchHipPrio or 1 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchHipPrio = v return true end },
            { Key = "ModMenu_AT_Hip_Bone", UI = AliasMap.Switcher, Text = "      Bone Target", ExpandHandle = "ModMenu_AT_Hip_Ex", SwitcherText = {"Head","Chest","Stomach","Pelvis"}, SwitcherValue = {1,2,3,4}, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchHipBone or 1 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchHipBone = v return true end },
            { Key = "ModMenu_AT_Hip_Cond", UI = AliasMap.Slider, Text = "      Condition ( - 1:Aim when firing 2:Always aim)", ExpandHandle = "ModMenu_AT_Hip_Ex", MinValue = 1, MaxValue = 2, min = 1, max = 2, Min = 1, Max = 2, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchHipCond or 1 end, SetFunc = function(c,v) local val = math.floor(v+0.5); if val < 1 then val = 1 end; if val > 2 then val = 2 end; _G.GTLModState.CustomTextData.AimTouchHipCond = val return true end },
            { Key = "ModMenu_AT_Hip_Spd", UI = AliasMap.Slider, Text = "      Aim / Speed Smooth  (60 perfect)", ExpandHandle = "ModMenu_AT_Hip_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchHipSpeed or 50 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchHipSpeed = v return true end },
            { Key = "ModMenu_AT_Hip_FOV", UI = AliasMap.Slider, Text = "      FOV Range (20 perfect)", ExpandHandle = "ModMenu_AT_Hip_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchHipFOV or 30 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchHipFOV = v return true end },
            { Key = "ModMenu_AT_Hip_Dist", UI = AliasMap.Slider, Text = "      Distance (40 safe)", ExpandHandle = "ModMenu_AT_Hip_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return math.floor((_G.GTLModState.CustomTextData.AimTouchHipDist or 250) / 5) end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchHipDist = v * 5 return true end },
            -- SCOPE ALL
            { Key = "ModMenu_AT_ScopeAll_Ex", UI = AliasMap.TitleSwitcher, Text = "   ▶ Scoped Aimbot (All Weapons - Set up, toggle scope off/on)", ExpandHandle = "ModMenu_AT_Ex", ExpandIndex = 0, GetFunc = function() return _G.GTLModConfig.AimTouchScopeAll end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchScopeAll = v return true end },
            { Key = "ModMenu_AT_ScopeAll_IgKnock", UI = AliasMap.Switcher, Text = "      Ignore Knocked Enemies", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchScopeIgKnock end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchScopeIgKnock = v return true end },
            { Key = "ModMenu_AT_ScopeAll_IgBot", UI = AliasMap.Switcher, Text = "      Ignore Bots", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchScopeIgBot end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchScopeIgBot = v return true end },
            { Key = "ModMenu_AT_ScopeAll_Vis", UI = AliasMap.Switcher, Text = "      Visibility Check", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchScopeVisCheck end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchScopeVisCheck = v return true end },
            { Key = "ModMenu_AT_ScopeAll_Prio", UI = AliasMap.Switcher, Text = "      Scope Terget", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", SwitcherText = {"Crosshair","Distance","HP","HP%"}, SwitcherValue = {1,2,3,4}, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchScopePrio or 1 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchScopePrio = v return true end },
            { Key = "ModMenu_AT_ScopeAll_Bone", UI = AliasMap.Switcher, Text = "      Bone Target ", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", SwitcherText = {"Head","Chest","Stomach","Pelvis"}, SwitcherValue = {1,2,3,4}, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchScopeBone or 2 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchScopeBone = v return true end },
            { Key = "ModMenu_AT_ScopeAll_Cond", UI = AliasMap.Slider, Text = "      Condition (1:Aim when firing 2:Always aim)", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", MinValue = 1, MaxValue = 2, min = 1, max = 2, Min = 1, Max = 2, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchScopeCond or 1 end, SetFunc = function(c,v) local val = math.floor(v+0.5); if val < 1 then val = 1 end; if val > 2 then val = 2 end; _G.GTLModState.CustomTextData.AimTouchScopeCond = val return true end },
            { Key = "ModMenu_AT_ScopeAll_Spd", UI = AliasMap.Slider, Text = "      Scope Aim/ Speed (70 perfect)", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchScopeSpeed or 40 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchScopeSpeed = v return true end },
            { Key = "ModMenu_AT_ScopeAll_FOV", UI = AliasMap.Slider, Text = "      FOV Range (20 safe)", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchScopeFOV or 20 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchScopeFOV = v return true end },
            { Key = "ModMenu_AT_ScopeAll_Dist", UI = AliasMap.Slider, Text = "      Distance (50 safe)", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return math.floor((_G.GTLModState.CustomTextData.AimTouchScopeDist or 300) / 5) end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchScopeDist = v * 5 return true end },
            { Key = "ModMenu_AT_ScopeAll_Pred", UI = AliasMap.Slider, Text = "      Scope Movement Prediction ", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", MinValue = 0, MaxValue = 100, min = 0, max = 100, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchScopePred or 0 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchScopePred = v return true end },
            { Key = "ModMenu_AT_ScopeAll_Recoil", UI = AliasMap.Slider, Text = "      Recoil အနည်း/အများ (set 3-4% is good for long range)", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", MinValue = 0, MaxValue = 50, min = 0, max = 50, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchScopeRecoil or 0 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchScopeRecoil = v return true end },
            { Key = "ModMenu_AT_ScopeAll_AntiOverhead", UI = AliasMap.Switcher, Text = "      Anti Overhead (No Recoil/Shake)", ExpandHandle = "ModMenu_AT_ScopeAll_Ex", GetFunc = function() return _G.GTLModConfig.AntiOverheadScopeAll end, SetFunc = function(c,v) _G.GTLModConfig.AntiOverheadScopeAll = v return true end },
              -- SHOTGUN
            { Key = "ModMenu_AT_SG_Ex", UI = AliasMap.TitleSwitcher, Text = "   ▶ Shotgun Aimbot ", ExpandHandle = "ModMenu_AT_Ex", ExpandIndex = 0, GetFunc = function() return _G.GTLModConfig.AimTouchSG end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchSG = v return true end },
            { Key = "ModMenu_AT_SG_AutoFire", UI = AliasMap.Switcher, Text = "      Auto Fire (may cause damage bug if not firing manually)", ExpandHandle = "ModMenu_AT_SG_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchSGAutoFire end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchSGAutoFire = v return true end },
            { Key = "ModMenu_AT_SG_IgKnock", UI = AliasMap.Switcher, Text = "      Ignore Knocked Enemies", ExpandHandle = "ModMenu_AT_SG_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchSGIgKnock end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchSGIgKnock = v return true end },
            { Key = "ModMenu_AT_SG_IgBot", UI = AliasMap.Switcher, Text = "      Ignore Bots", ExpandHandle = "ModMenu_AT_SG_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchSGIgBot end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchSGIgBot = v return true end },
            { Key = "ModMenu_AT_SG_Vis", UI = AliasMap.Switcher, Text = "      Visibility Check", ExpandHandle = "ModMenu_AT_SG_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchSGVisCheck end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchSGVisCheck = v return true end },
            { Key = "ModMenu_AT_SG_Prio", UI = AliasMap.Switcher, Text = "      Priority (Prioritas)", ExpandHandle = "ModMenu_AT_SG_Ex", SwitcherText = {"Center","Distance","HP","HP%"}, SwitcherValue = {1,2,3,4}, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSGPrio or 1 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchSGPrio = v return true end },
            { Key = "ModMenu_AT_SG_Bone", UI = AliasMap.Switcher, Text = "      Bone Target", ExpandHandle = "ModMenu_AT_SG_Ex", SwitcherText = {"Head","Chest","Stomach","Pelvis"}, SwitcherValue = {1,2,3,4}, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSGBone or 2 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchSGBone = v return true end },
            { Key = "ModMenu_AT_SG_Cond", UI = AliasMap.Slider, Text = "      Condition (1:Aim when firing 2:Always aim)", ExpandHandle = "ModMenu_AT_SG_Ex", MinValue = 1, MaxValue = 2, min = 1, max = 2, Min = 1, Max = 2, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSGCond or 1 end, SetFunc = function(c,v) local val = math.floor(v+0.5); if val < 1 then val = 1 end; if val > 2 then val = 2 end; _G.GTLModState.CustomTextData.AimTouchSGCond = val return true end },
            { Key = "ModMenu_AT_SG_Spd", UI = AliasMap.Slider, Text = "      Smoothing / Speed (1-100)", ExpandHandle = "ModMenu_AT_SG_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSGSpeed or 80 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchSGSpeed = v return true end },
            { Key = "ModMenu_AT_SG_FOV", UI = AliasMap.Slider, Text = "      FOV Range (1-100)", ExpandHandle = "ModMenu_AT_SG_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSGFOV or 40 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchSGFOV = v return true end },
            { Key = "ModMenu_AT_SG_Dist", UI = AliasMap.Slider, Text = "      Distance (1-100m)", ExpandHandle = "ModMenu_AT_SG_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSGDist or 30 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchSGDist = v return true end },
            -- SNIPER
            { Key = "ModMenu_AT_Sniper_Ex", UI = AliasMap.TitleSwitcher, Text = "   ▶ Scoped Aimbot (Sniper Rifles Only)", ExpandHandle = "ModMenu_AT_Ex", ExpandIndex = 0, GetFunc = function() return _G.GTLModConfig.AimTouchScopeSniper end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchScopeSniper = v return true end },
            { Key = "ModMenu_AT_Sniper_IgKnock", UI = AliasMap.Switcher, Text = "      Ignore Knocked Enemies", ExpandHandle = "ModMenu_AT_Sniper_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchSniperIgKnock end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchSniperIgKnock = v return true end },
            { Key = "ModMenu_AT_Sniper_IgBot", UI = AliasMap.Switcher, Text = "      Ignore Bots", ExpandHandle = "ModMenu_AT_Sniper_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchSniperIgBot end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchSniperIgBot = v return true end },
            { Key = "ModMenu_AT_Sniper_Vis", UI = AliasMap.Switcher, Text = "      Visibility Check", ExpandHandle = "ModMenu_AT_Sniper_Ex", GetFunc = function() return _G.GTLModConfig.AimTouchSniperVisCheck end, SetFunc = function(c,v) _G.GTLModConfig.AimTouchSniperVisCheck = v return true end },
            { Key = "ModMenu_AT_Sniper_Prio", UI = AliasMap.Switcher, Text = "      Priority (Prioritas)", ExpandHandle = "ModMenu_AT_Sniper_Ex", SwitcherText = {"Center","Distance","HP","HP%"}, SwitcherValue = {1,2,3,4}, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSniperPrio or 1 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchSniperPrio = v return true end },
            { Key = "ModMenu_AT_Sniper_Bone", UI = AliasMap.Switcher, Text = "      Bone Target", ExpandHandle = "ModMenu_AT_Sniper_Ex", SwitcherText = {"Head","Chest","Stomach","Pelvis"}, SwitcherValue = {1,2,3,4}, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSniperBone or 1 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchSniperBone = v return true end },
            { Key = "ModMenu_AT_Sniper_Cond", UI = AliasMap.Slider, Text = "      Condition (1:Aim when firing 2:Always aim)", ExpandHandle = "ModMenu_AT_Sniper_Ex", MinValue = 1, MaxValue = 2, min = 1, max = 2, Min = 1, Max = 2, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSniperCond or 2 end, SetFunc = function(c,v) local val = math.floor(v+0.5); if val < 1 then val = 1 end; if val > 2 then val = 2 end; _G.GTLModState.CustomTextData.AimTouchSniperCond = val return true end },
            { Key = "ModMenu_AT_Sniper_Spd", UI = AliasMap.Slider, Text = "      Smoothing / Speed (1-100)", ExpandHandle = "ModMenu_AT_Sniper_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSniperSpeed or 30 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchSniperSpeed = v return true end },
            { Key = "ModMenu_AT_Sniper_FOV", UI = AliasMap.Slider, Text = "      FOV Range (1-100)", ExpandHandle = "ModMenu_AT_Sniper_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSniperFOV or 20 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchSniperFOV = v return true end },
            { Key = "ModMenu_AT_Sniper_Dist", UI = AliasMap.Slider, Text = "      Distance (1-500m)", ExpandHandle = "ModMenu_AT_Sniper_Ex", MinValue = 1, MaxValue = 100, min = 1, max = 100, GetFunc = function() return math.floor((_G.GTLModState.CustomTextData.AimTouchSniperDist or 400) / 5) end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchSniperDist = v * 5 return true end },
            { Key = "ModMenu_AT_Sniper_Pred", UI = AliasMap.Slider, Text = "      Movement Prediction (0-100)", ExpandHandle = "ModMenu_AT_Sniper_Ex", MinValue = 0, MaxValue = 100, min = 0, max = 100, GetFunc = function() return _G.GTLModState.CustomTextData.AimTouchSniperPred or 0 end, SetFunc = function(c,v) _G.GTLModState.CustomTextData.AimTouchSniperPred = v return true end }
        }

end

-- ============== AIMBOT :: aimbot_menu_pro.lua (builder) ==============
--[[============================================================
  AIMBOT PACK  |  aimbot_menu_pro.lua
  ستاك قائمة AIMBOT PRO  (Hip / Scope / Sniper / SG / Mortar)
  ============================================================]]--

function _G.AIMBOT_BuildProStack(AliasMap)
    if type(AliasMap) ~= "table" then AliasMap = _G.AliasMap or {} end
        -- ================= AIMBOT PRO (dedicated section, @J_O_7_3) =================
        local function APGet(key, dflt)
            local st = _G.GTLModState and _G.GTLModState.CustomTextData
            if type(st) == "table" and st[key] ~= nil then return st[key] end
            return dflt
        end
        local function APSet(key, val)
            if type(_G.GTLModState) ~= "table" then _G.GTLModState = {} end
            if type(_G.GTLModState.CustomTextData) ~= "table" then _G.GTLModState.CustomTextData = {} end
            _G.GTLModState.CustomTextData[key] = val
            return true
        end

    return {
            { Key = "ModMenu_AimPro_Head", UI = AliasMap.Title, Text = "❏ AIMBOT PRO — MLFOC" },
            { Key = "ModMenu_AimPro_Ex", UI = AliasMap.TitleSwitcher, Text = "▶ AIMBOT PRO (Touch Aim)", ExpandIndex = 0,
              GetFunc = function() return _G.GTLModConfig.AimProEnable end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProEnable = v return true end },

            -- ---------- HIPFIRE ----------
            { Key = "ModMenu_AimPro_Hip_Ex", UI = AliasMap.TitleSwitcher, Text = "   ▶ Hipfire Aimbot", ExpandHandle = "ModMenu_AimPro_Ex", ExpandIndex = 0,
              GetFunc = function() return _G.GTLModConfig.AimProHipfire end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProHipfire = v return true end },
            { Key = "ModMenu_AimPro_Hip_Prio", UI = AliasMap.Switcher, Text = "      Target Priority", ExpandHandle = "ModMenu_AimPro_Hip_Ex",
              SwitcherText = {"Crosshair","Distance","HP","HP%"}, SwitcherValue = {1,2,3,4},
              GetFunc = function() return APGet("AimProHipPrio", 1) end,
              SetFunc = function(c, v) return APSet("AimProHipPrio", v) end },
            { Key = "ModMenu_AimPro_Hip_Bone", UI = AliasMap.Switcher, Text = "      Bone Target", ExpandHandle = "ModMenu_AimPro_Hip_Ex",
              SwitcherText = {"Head","Chest","Stomach","Pelvis"}, SwitcherValue = {1,2,3,4},
              GetFunc = function() return APGet("AimProHipBone", 1) end,
              SetFunc = function(c, v) return APSet("AimProHipBone", v) end },
            { Key = "ModMenu_AimPro_Hip_Speed", UI = AliasMap.Slider, Text = "      Speed Smooth (100 = stock, 120 = fastest)", ExpandHandle = "ModMenu_AimPro_Hip_Ex",
              MinValue = 100, MaxValue = 120, min = 100, max = 120,
              GetFunc = function() return APGet("AimProHipSpeed", 100) end,
              SetFunc = function(c, v) return APSet("AimProHipSpeed", v) end },
            { Key = "ModMenu_AimPro_Hip_FOV", UI = AliasMap.Slider, Text = "      FOV Range", ExpandHandle = "ModMenu_AimPro_Hip_Ex",
              MinValue = 1, MaxValue = 100, min = 1, max = 100,
              GetFunc = function() return APGet("AimProHipFOV", 30) end,
              SetFunc = function(c, v) return APSet("AimProHipFOV", v) end },
            { Key = "ModMenu_AimPro_Hip_Dist", UI = AliasMap.Slider, Text = "      Distance (meters)", ExpandHandle = "ModMenu_AimPro_Hip_Ex",
              MinValue = 10, MaxValue = 1000, min = 10, max = 1000,
              GetFunc = function() return APGet("AimProHipDist", 100) end,
              SetFunc = function(c, v) return APSet("AimProHipDist", v) end },
            { Key = "ModMenu_AimPro_Hip_Pred", UI = AliasMap.Slider, Text = "      Prediction", ExpandHandle = "ModMenu_AimPro_Hip_Ex",
              MinValue = 0, MaxValue = 100, min = 0, max = 100,
              GetFunc = function() return APGet("AimProHipPred", 0) end,
              SetFunc = function(c, v) return APSet("AimProHipPred", v) end },
            { Key = "ModMenu_AimPro_Hip_Vis", UI = AliasMap.Switcher, Text = "      Visibility Check", ExpandHandle = "ModMenu_AimPro_Hip_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProHipVisCheck end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProHipVisCheck = v return true end },
            { Key = "ModMenu_AimPro_Hip_IgKnock", UI = AliasMap.Switcher, Text = "      Ignore Knocked", ExpandHandle = "ModMenu_AimPro_Hip_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProHipIgKnock end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProHipIgKnock = v return true end },
            { Key = "ModMenu_AimPro_Hip_IgBot", UI = AliasMap.Switcher, Text = "      Ignore Bots", ExpandHandle = "ModMenu_AimPro_Hip_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProHipIgBot end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProHipIgBot = v return true end },

            -- ---------- SCOPED (ALL WEAPONS) ----------
            { Key = "ModMenu_AimPro_Scope_Ex", UI = AliasMap.TitleSwitcher, Text = "   ▶ Scoped Aimbot (All Weapons)", ExpandHandle = "ModMenu_AimPro_Ex", ExpandIndex = 0,
              GetFunc = function() return _G.GTLModConfig.AimProScopeAll end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProScopeAll = v return true end },
            { Key = "ModMenu_AimPro_Scope_Prio", UI = AliasMap.Switcher, Text = "      Target Priority", ExpandHandle = "ModMenu_AimPro_Scope_Ex",
              SwitcherText = {"Crosshair","Distance","HP","HP%"}, SwitcherValue = {1,2,3,4},
              GetFunc = function() return APGet("AimProScopePrio", 1) end,
              SetFunc = function(c, v) return APSet("AimProScopePrio", v) end },
            { Key = "ModMenu_AimPro_Scope_Bone", UI = AliasMap.Switcher, Text = "      Bone Target", ExpandHandle = "ModMenu_AimPro_Scope_Ex",
              SwitcherText = {"Head","Chest","Stomach","Pelvis"}, SwitcherValue = {1,2,3,4},
              GetFunc = function() return APGet("AimProScopeBone", 2) end,
              SetFunc = function(c, v) return APSet("AimProScopeBone", v) end },
            { Key = "ModMenu_AimPro_Scope_Speed", UI = AliasMap.Slider, Text = "      Speed Smooth (100 = stock, 120 = fastest)", ExpandHandle = "ModMenu_AimPro_Scope_Ex",
              MinValue = 100, MaxValue = 120, min = 100, max = 120,
              GetFunc = function() return APGet("AimProScopeSpeed", 100) end,
              SetFunc = function(c, v) return APSet("AimProScopeSpeed", v) end },
            { Key = "ModMenu_AimPro_Scope_FOV", UI = AliasMap.Slider, Text = "      FOV Range", ExpandHandle = "ModMenu_AimPro_Scope_Ex",
              MinValue = 1, MaxValue = 100, min = 1, max = 100,
              GetFunc = function() return APGet("AimProScopeFOV", 30) end,
              SetFunc = function(c, v) return APSet("AimProScopeFOV", v) end },
            { Key = "ModMenu_AimPro_Scope_Dist", UI = AliasMap.Slider, Text = "      Distance (meters)", ExpandHandle = "ModMenu_AimPro_Scope_Ex",
              MinValue = 10, MaxValue = 1000, min = 10, max = 1000,
              GetFunc = function() return APGet("AimProScopeDist", 200) end,
              SetFunc = function(c, v) return APSet("AimProScopeDist", v) end },
            { Key = "ModMenu_AimPro_Scope_Pred", UI = AliasMap.Slider, Text = "      Prediction", ExpandHandle = "ModMenu_AimPro_Scope_Ex",
              MinValue = 0, MaxValue = 100, min = 0, max = 100,
              GetFunc = function() return APGet("AimProScopePred", 0) end,
              SetFunc = function(c, v) return APSet("AimProScopePred", v) end },
            { Key = "ModMenu_AimPro_Scope_Vis", UI = AliasMap.Switcher, Text = "      Visibility Check", ExpandHandle = "ModMenu_AimPro_Scope_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProScopeVisCheck end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProScopeVisCheck = v return true end },
            { Key = "ModMenu_AimPro_Scope_IgKnock", UI = AliasMap.Switcher, Text = "      Ignore Knocked", ExpandHandle = "ModMenu_AimPro_Scope_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProScopeIgKnock end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProScopeIgKnock = v return true end },
            { Key = "ModMenu_AimPro_Scope_IgBot", UI = AliasMap.Switcher, Text = "      Ignore Bots", ExpandHandle = "ModMenu_AimPro_Scope_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProScopeIgBot end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProScopeIgBot = v return true end },

            -- ---------- SNIPER SCOPED ----------
            { Key = "ModMenu_AimPro_Sniper_Ex", UI = AliasMap.TitleSwitcher, Text = "   ▶ Sniper Scoped Aimbot (DMR / SR)", ExpandHandle = "ModMenu_AimPro_Ex", ExpandIndex = 0,
              GetFunc = function() return _G.GTLModConfig.AimProScopeSniper end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProScopeSniper = v return true end },
            { Key = "ModMenu_AimPro_Sniper_Prio", UI = AliasMap.Switcher, Text = "      Target Priority", ExpandHandle = "ModMenu_AimPro_Sniper_Ex",
              SwitcherText = {"Crosshair","Distance","HP","HP%"}, SwitcherValue = {1,2,3,4},
              GetFunc = function() return APGet("AimProSniperPrio", 1) end,
              SetFunc = function(c, v) return APSet("AimProSniperPrio", v) end },
            { Key = "ModMenu_AimPro_Sniper_Bone", UI = AliasMap.Switcher, Text = "      Bone Target", ExpandHandle = "ModMenu_AimPro_Sniper_Ex",
              SwitcherText = {"Head","Chest","Stomach","Pelvis"}, SwitcherValue = {1,2,3,4},
              GetFunc = function() return APGet("AimProSniperBone", 1) end,
              SetFunc = function(c, v) return APSet("AimProSniperBone", v) end },
            { Key = "ModMenu_AimPro_Sniper_Speed", UI = AliasMap.Slider, Text = "      Speed Smooth (100 = stock, 120 = fastest)", ExpandHandle = "ModMenu_AimPro_Sniper_Ex",
              MinValue = 100, MaxValue = 120, min = 100, max = 120,
              GetFunc = function() return APGet("AimProSniperSpeed", 100) end,
              SetFunc = function(c, v) return APSet("AimProSniperSpeed", v) end },
            { Key = "ModMenu_AimPro_Sniper_FOV", UI = AliasMap.Slider, Text = "      FOV Range", ExpandHandle = "ModMenu_AimPro_Sniper_Ex",
              MinValue = 1, MaxValue = 100, min = 1, max = 100,
              GetFunc = function() return APGet("AimProSniperFOV", 20) end,
              SetFunc = function(c, v) return APSet("AimProSniperFOV", v) end },
            { Key = "ModMenu_AimPro_Sniper_Dist", UI = AliasMap.Slider, Text = "      Distance (meters)", ExpandHandle = "ModMenu_AimPro_Sniper_Ex",
              MinValue = 10, MaxValue = 1000, min = 10, max = 1000,
              GetFunc = function() return APGet("AimProSniperDist", 400) end,
              SetFunc = function(c, v) return APSet("AimProSniperDist", v) end },
            { Key = "ModMenu_AimPro_Sniper_Pred", UI = AliasMap.Slider, Text = "      Prediction", ExpandHandle = "ModMenu_AimPro_Sniper_Ex",
              MinValue = 0, MaxValue = 100, min = 0, max = 100,
              GetFunc = function() return APGet("AimProSniperPred", 0) end,
              SetFunc = function(c, v) return APSet("AimProSniperPred", v) end },
            { Key = "ModMenu_AimPro_Sniper_Vis", UI = AliasMap.Switcher, Text = "      Visibility Check", ExpandHandle = "ModMenu_AimPro_Sniper_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProSniperVisCheck end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProSniperVisCheck = v return true end },
            { Key = "ModMenu_AimPro_Sniper_IgKnock", UI = AliasMap.Switcher, Text = "      Ignore Knocked", ExpandHandle = "ModMenu_AimPro_Sniper_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProSniperIgKnock end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProSniperIgKnock = v return true end },
            { Key = "ModMenu_AimPro_Sniper_IgBot", UI = AliasMap.Switcher, Text = "      Ignore Bots", ExpandHandle = "ModMenu_AimPro_Sniper_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProSniperIgBot end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProSniperIgBot = v return true end },

            -- ---------- SHOTGUN ----------
            { Key = "ModMenu_AimPro_SG_Ex", UI = AliasMap.TitleSwitcher, Text = "   ▶ Shotgun Aimbot", ExpandHandle = "ModMenu_AimPro_Ex", ExpandIndex = 0,
              GetFunc = function() return _G.GTLModConfig.AimProSG end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProSG = v return true end },
            { Key = "ModMenu_AimPro_SG_Prio", UI = AliasMap.Switcher, Text = "      Target Priority", ExpandHandle = "ModMenu_AimPro_SG_Ex",
              SwitcherText = {"Crosshair","Distance","HP","HP%"}, SwitcherValue = {1,2,3,4},
              GetFunc = function() return APGet("AimProSGPrio", 1) end,
              SetFunc = function(c, v) return APSet("AimProSGPrio", v) end },
            { Key = "ModMenu_AimPro_SG_Bone", UI = AliasMap.Switcher, Text = "      Bone Target", ExpandHandle = "ModMenu_AimPro_SG_Ex",
              SwitcherText = {"Head","Chest","Stomach","Pelvis"}, SwitcherValue = {1,2,3,4},
              GetFunc = function() return APGet("AimProSGBone", 2) end,
              SetFunc = function(c, v) return APSet("AimProSGBone", v) end },
            { Key = "ModMenu_AimPro_SG_Speed", UI = AliasMap.Slider, Text = "      Speed Smooth (100 = stock, 120 = fastest)", ExpandHandle = "ModMenu_AimPro_SG_Ex",
              MinValue = 100, MaxValue = 120, min = 100, max = 120,
              GetFunc = function() return APGet("AimProSGSpeed", 100) end,
              SetFunc = function(c, v) return APSet("AimProSGSpeed", v) end },
            { Key = "ModMenu_AimPro_SG_FOV", UI = AliasMap.Slider, Text = "      FOV Range", ExpandHandle = "ModMenu_AimPro_SG_Ex",
              MinValue = 1, MaxValue = 100, min = 1, max = 100,
              GetFunc = function() return APGet("AimProSGFOV", 40) end,
              SetFunc = function(c, v) return APSet("AimProSGFOV", v) end },
            { Key = "ModMenu_AimPro_SG_Dist", UI = AliasMap.Slider, Text = "      Distance (meters)", ExpandHandle = "ModMenu_AimPro_SG_Ex",
              MinValue = 5, MaxValue = 200, min = 5, max = 200,
              GetFunc = function() return APGet("AimProSGDist", 30) end,
              SetFunc = function(c, v) return APSet("AimProSGDist", v) end },
            { Key = "ModMenu_AimPro_SG_Vis", UI = AliasMap.Switcher, Text = "      Visibility Check", ExpandHandle = "ModMenu_AimPro_SG_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProSGVisCheck end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProSGVisCheck = v return true end },
            { Key = "ModMenu_AimPro_SG_IgKnock", UI = AliasMap.Switcher, Text = "      Ignore Knocked", ExpandHandle = "ModMenu_AimPro_SG_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProSGIgKnock end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProSGIgKnock = v return true end },
            { Key = "ModMenu_AimPro_SG_IgBot", UI = AliasMap.Switcher, Text = "      Ignore Bots", ExpandHandle = "ModMenu_AimPro_SG_Ex",
              GetFunc = function() return _G.GTLModConfig.AimProSGIgBot end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProSGIgBot = v return true end },

            -- ---------- MORTAR ----------
            { Key = "ModMenu_AimPro_Mortar", UI = AliasMap.Switcher, Text = "   Mortar Aimbot (placed only)",
              GetFunc = function() return _G.GTLModConfig.AimProMortar end,
              SetFunc = function(c, v) _G.GTLModConfig.AimProMortar = v return true end },
            { Key = "ModMenu_AimPro_Mortar_FOV", UI = AliasMap.Slider, Text = "      Mortar FOV Range", ExpandHandle = "ModMenu_AimPro_Ex",
              MinValue = 1, MaxValue = 1000, min = 1, max = 1000,
              GetFunc = function() return APGet("AimProMortarFOV", 360) end,
              SetFunc = function(c, v) return APSet("AimProMortarFOV", v) end },
            { Key = "ModMenu_AimPro_Mortar_Pred", UI = AliasMap.Slider, Text = "      Mortar Prediction", ExpandHandle = "ModMenu_AimPro_Ex",
              MinValue = 0, MaxValue = 100, min = 0, max = 100,
              GetFunc = function() return APGet("AimProMortarPred", 0) end,
              SetFunc = function(c, v) return APSet("AimProMortarPred", v) end },
        }

end

-- ================== AIMBOT :: aimbot_loop.lua ==================
--[[============================================================
  AIMBOT PACK  |  aimbot_loop.lua
  حلقة التشغيل 60fps (0.016s) + ربط الـ Aim Assist بالسلاح الحالي.
  ============================================================]]--

_G.AIMBOT_RT = _G.AIMBOT_RT or { token = 0, running = false, ticks = 0 }

local function AimBotTick()
    local rt = _G.AIMBOT_RT
    local myToken = rt.token

    -- [FIX V3] برّا المباراة: ما نلمس اللعبة، بس نأجّل التكّة
    do
        local GS_ = _G.GameStatus
        if GS_ and type(GS_.IsInFightingStatus) == "function" then
            local okF, inF = pcall(GS_.IsInFightingStatus)
            if okF and inF == false then
                if rt.token == myToken and rt.running then
                    pcall(function() _G.AIMBOT_Schedule(0.5, AimBotTick) end)
                end
                return
            end
        end
    end

    local okGameplay, GameplayData = pcall(require, "GameLua.GameCore.Data.GameplayData")
    if okGameplay and GameplayData then
        pcall(function()
            local cfg = _G.GTLModConfig or {}

            -- 1) Touch Aimbot (V2)
            if cfg.AimTouchEnable and type(_G.AimTouch) == "function" then
                _G.AimTouch()
            end

            -- 2) Aimbot Pro
            if cfg.AimProEnable and type(_G.AimTouchPro) == "function" then
                _G.AimTouchPro()
            end

            -- 3) Aim Assist على السلاح الحالي + تعويض الارتداد
            if cfg.CustomAimbot or cfg.CustomAimbotClose or cfg.Crosshair then
                local pc = GameplayData.GetPlayerController and GameplayData.GetPlayerController()
                local lp = GameplayData.GetPlayerCharacter and GameplayData.GetPlayerCharacter()
                if pc and lp then
                    local wep = nil
                    pcall(function()
                        if lp.WeaponManagerComponent then
                            wep = lp.WeaponManagerComponent.CurrentWeaponReplicated
                        end
                        if not wep and type(lp.GetCurrentShootWeapon) == "function" then
                            wep = lp:GetCurrentShootWeapon()
                        end
                    end)
                    if wep and _G.AIMBOT_ApplyAutoAim then _G.AIMBOT_ApplyAutoAim(wep) end
                    if _G.AIMBOT_RecoilTick then _G.AIMBOT_RecoilTick(pc, lp) end
                end
            end

            rt.ticks = (rt.ticks or 0) + 1
        end)
    end

    -- ما تكمل إذا انوقفنا أو تغيّر التوكن
    if _G.AIMBOT_RT.token ~= myToken or not _G.AIMBOT_RT.running then return end

    -- [FIX] إذا ولا ميزة مفعّلة: ننقص التكّة لـ 0.35ث بدل 60fps (تخفيف على اللعبة وقت اللودنق)
    local cf = _G.GTLModConfig or {}
    local anyOn = cf.AimTouchEnable or cf.AimProEnable or cf.CustomAimbot
               or cf.CustomAimbotClose or cf.Crosshair
    if anyOn then
        _G.AIMBOT_Schedule(0.016, AimBotTick)
    else
        _G.AIMBOT_Schedule(0.35, AimBotTick)
    end
end

-- مجدول موحّد: time_ticker ← _ticker ← timer.SetGameTimer
function _G.AIMBOT_Schedule(delay, fn)
    local done = false
    pcall(function()
        local ticker = _G.Jooxs_TICKER or _G._ticker
        if not ticker then
            local okT, t = pcall(require, "common.time_ticker")
            if okT then ticker = t end
        end
        if type(ticker) == "table" and type(ticker.AddTimerOnce) == "function" then
            ticker.AddTimerOnce(delay, fn)
            done = true
        end
    end)
    if done then return true end
    return (pcall(function()
        local t = require("timer")
        if t and t.SetGameTimer then t.SetGameTimer(delay, false, fn) end
    end))
end

function _G.AIMBOT_Start()
    local rt = _G.AIMBOT_RT
    if rt.running then return true end
    rt.token = (rt.token or 0) + 1
    rt.running = true
    AimBotTick()
    return true
end

function _G.AIMBOT_Stop()
    local rt = _G.AIMBOT_RT
    rt.running = false
    rt.token = (rt.token or 0) + 1
    return true
end

function _G.AIMBOT_IsRunning()
    return _G.AIMBOT_RT.running == true
end

-- ================== AIMBOT :: aimbot_engine.lua ==================
--[[============================================================
  AIMBOT PACK  |  aimbot_engine.lua
  نقطة الدخول الموحّدة: تحميل → تشغيل → قائمة → إيقاف.
  ============================================================]]--

_G.AIMBOT_PACK = _G.AIMBOT_PACK or {
    version = "1.0",
    files   = {},
    loaded  = false,
}

-- عنوانين القائمة بالتصنيف الأصلي
function _G.AIMBOT_BuildNativeStack(AliasMap)
    AliasMap = AliasMap or _G.AliasMap
    return {
        { Key = "Cat_Aimbot_Force", Text = "➠ TOUCH AIMBOT",      Stack = _G.AIM_StackTouch },
        { Key = "Cat_Aimbot_Pro",   Text = "➠ AIMBOT PRO (NEW)",  Stack = _G.AIM_StackPro },
    }
end

-- يحط القائمة جوّا SettingPageDefine.ModMenu (نفس مكانها الأصلي)
function _G.AIMBOT_InstallMenu(SettingPageDefine, AliasMap)
    if type(SettingPageDefine) ~= "table" then return false, "SettingPageDefine مش موجود" end
    AliasMap = AliasMap or _G.AliasMap or {}

    local page = SettingPageDefine.ModMenu
    if type(page) ~= "table" then
        page = {
            Key = "ModMenu",
            Text = "❏ AIMBOT MENU",
            UIKey = "Setting_Page_Privacy",
            Category = {},
        }
        SettingPageDefine.ModMenu = page
    end
    page.Category = page.Category or {}

    local newCats = _G.AIMBOT_BuildNativeStack(AliasMap)
    for _, cat in ipairs(newCats) do
        local found = false
        for i = #page.Category, 1, -1 do
            if page.Category[i] and page.Category[i].Key == cat.Key then
                page.Category[i] = cat
                found = true
                break
            end
        end
        if not found then table.insert(page.Category, cat) end
    end
    return true
end

-- التهيئة الكاملة
-- opts = { Start = true/false, SettingPageDefine = ..., AliasMap = ... }
function _G.AIMBOT_Init(opts)
    opts = opts or {}
    local self = _G.AIMBOT_PACK

    local okCfg = pcall(function()
        -- aimbot_config انحمل قبل هالملف، بس منأكد
        assert(type(_G.GTLModConfig) == "table", "config not loaded")
    end)
    if not okCfg then return false, "aimbot_config.lua لازم ينحمّل أول" end

    if opts.SettingPageDefine then
        pcall(function() _G.AIMBOT_InstallMenu(opts.SettingPageDefine, opts.AliasMap) end)
    end

    if opts.Start ~= false then _G.AIMBOT_Start() end

    self.loaded = true
    return true
end

function _G.AIMBOT_Shutdown()
    _G.AIMBOT_Stop()
    pcall(function() _G.AIMBOT_ApplyAutoAim(nil) end)
    return true
end

-- فحص سريع: هل كل الوحدات موجودة؟
function _G.AIMBOT_SelfTest()
    local r = {}
    r.config   = type(_G.GTLModConfig) == "table"
    r.tuning   = type(_G.GTLModState) == "table" and type(_G.GTLModState.CustomTextData) == "table"
    r.targets  = type(_G.GetEnemyTargetsFromActors) == "function"
    r.touch    = type(_G.AimTouch) == "function"
    r.pro      = type(_G.AimTouchPro) == "function"
    r.autoaim  = type(_G.AIMBOT_ApplyAutoAim) == "function"
    r.menuTouch= type(_G.AIM_StackTouch) == "table"
    r.menuPro  = type(_G.AIM_StackPro) == "table"
    r.loop     = type(_G.AIMBOT_Start) == "function"
    local ok = true
    for k, v in pairs(r) do if not v then ok = false end end
    r.allOk = ok
    return r
end


-- ============================================================
-- ============ @J_O_7_3 UNIFIED MENU (ESP + AIMBOT) ==============
-- ============================================================

-- نصوص عناوين القائمة (أرقام محجوزة لتفادي أي تعارض مع نصوص اللعبة)
local Jooxs_TXT = {
    [998001] = "@J_O_7_3",
    [998002] = "❏ ESP",
    [998003] = "❖ AIMBOT",
    [998004] = "➠ AIMBOT PRO",
}

local Jooxs_OUR_CATS = { Cat_JooxsESP = true, Cat_JooxsAimTouch = true, Cat_JooxsAimPro = true }

-- ربط النصوص: بعض نسخ اللعبة تمرّر النص على LocUtil
local function JooxsHookLoc()
    local LocUtil = _G.LocUtil
    if type(LocUtil) ~= "table" then
        pcall(function() LocUtil = require("client.common.LocUtil") end)
    end
    if type(LocUtil) ~= "table" then return false end
    _G.LocUtil = LocUtil
    if LocUtil._JooxsTxtHooked then return true end
    for _, fn in ipairs({"GetLocalizeResStr", "GetText", "GetTextByID", "GetLocalText", "GetLocalizeStr"}) do
        local old = LocUtil[fn]
        if type(old) == "function" then
            LocUtil[fn] = function(id, ...)
                local v = Jooxs_TXT[id]
                if v then return v end
                return old(id, ...)
            end
        end
    end
    LocUtil._JooxsTxtHooked = true
    return true
end


-- بناء الكاتيغوري تبعنا من الحزمتين
-- [@J_O_7_3 FIX] تنظيف الستاك: أي عنصر بلا UI بالنسخة الحالية يشيله،
-- وأي GetFunc/SetFunc بيفشل ما يكسر رسم الصفحة كلها (كان سبب اختفاء القائمة).
local function JooxsSafeStack(stack, AM)
    if type(stack) ~= "table" then return {} end
    local fallback = AM.Switcher or AM.CheckBox or AM.Toggle or AM.Button or AM.TitleSwitcher
    local out = {}
    for i = 1, #stack do
        local item = stack[i]
        if type(item) == "table" and item.Key ~= nil then
            if item.UI == nil then item.UI = fallback end
            if item.UI ~= nil then
                local gf, sf = item.GetFunc, item.SetFunc
                if type(gf) == "function" then
                    item.GetFunc = function(...)
                        local ok, v = pcall(gf, ...)
                        if ok then return v end
                        return nil
                    end
                end
                if type(sf) == "function" then
                    item.SetFunc = function(...)
                        local ok, v = pcall(sf, ...)
                        if ok then return v end
                        return false
                    end
                end
                out[#out + 1] = item
            end
        end
    end
    return out
end

local function JooxsBuildCats(AM)
    AM = AM or _G.AliasMap or {}
    local espStack, touch, pro = {}, {}, {}

    -- ESP: لو دالة البناء ناقصة، نبني الستاك يدويًا من ESP_MENU
    pcall(function()
        if type(_G.ESP_BuildNativeStack) == "function" then
            espStack = _G.ESP_BuildNativeStack(AM) or {}
        end
    end)
    if #espStack == 0 and type(_G.ESP_MENU) == "table" then
        pcall(function()
            for gi, group in ipairs(_G.ESP_MENU) do
                espStack[#espStack + 1] = { Key = "ESPG_" .. gi, UI = AM.Title, Text = group.Title }
                for ii, item in ipairs(group.Items or {}) do
                    local k = item.Key
                    espStack[#espStack + 1] = {
                        Key = "ESPK_" .. tostring(k) .. "_" .. ii,
                        UI = AM.Switcher,
                        Text = item.Text,
                        GetFunc = function() return _G.ESP_Get(k) == true end,
                        SetFunc = function(_, v) _G.ESP_Set(k, v == true) return true end,
                    }
                end
            end
        end)
    end

    if type(_G.AIMBOT_BuildTouchStack) == "function" then
        pcall(function() touch = _G.AIMBOT_BuildTouchStack(AM) or {} end)
    end
    if type(_G.AIMBOT_BuildProStack) == "function" then
        pcall(function() pro = _G.AIMBOT_BuildProStack(AM) or {} end)
    end

    _G.AIM_StackTouch = touch
    _G.AIM_StackPro   = pro


    -- [V6] TOUCH + PRO مدموجين بقسم واحد (بدون Mod Skin)
    -- 
    local aimStack = {}
    local hasTitle = (AM ~= nil and AM.Title ~= nil)
    if #touch > 0 then
        if hasTitle then
            aimStack[#aimStack + 1] = { Key = "Cat_JooxsAimTitleTouch", UI = AM.Title, Text = "➠ TOUCH AIMBOT" }
        end
        for i = 1, #touch do aimStack[#aimStack + 1] = touch[i] end
    end
    if #pro > 0 then
        if hasTitle then
            aimStack[#aimStack + 1] = { Key = "Cat_JooxsAimTitlePro", UI = AM.Title, Text = "➠ AIMBOT PRO" }
        end
        for i = 1, #pro do aimStack[#aimStack + 1] = pro[i] end
    end

    return {
        { Key = "Cat_JooxsESP",      Text = 998002, Stack = JooxsSafeStack(espStack, AM) },
        { Key = "Cat_JooxsAimTouch", Text = 998003, Stack = JooxsSafeStack(aimStack, AM) },
    }
end

-- يحط كاتيغورياتنا فوق أي كاتيغوري موجود (بدون ما يمسح شي)
local function JooxsFillPage(page, AM)
    if type(page) ~= "table" then return false end
    page.Category = page.Category or {}

    local keep = {}
    for _, c in ipairs(page.Category) do
        if not (type(c) == "table" and Jooxs_OUR_CATS[c.Key]) then
            keep[#keep + 1] = c
        end
    end
    page.Category = keep

    local cats = JooxsBuildCats(AM)
    for i = #cats, 1, -1 do
        table.insert(page.Category, 1, cats[i])
    end
    return true
end

-- التثبيت الكامل: الصفحة + الكاتالوغ + هوك واجهة الإعدادات
local function JooxsInstallMenu()
    local okSPD, SPD = pcall(require, "client.logic.NewSetting.SettingPageDefine")
    if not okSPD or type(SPD) ~= "table" then SPD = _G.SettingPageDefine end
    if type(SPD) ~= "table" then return false, "SettingPageDefine" end

    local AM = nil
    local okAM, AMm = pcall(require, "client.slua.umg.NewSetting.Item.AliasMap")
    if okAM and type(AMm) == "table" then AM = AMm end
    if type(AM) ~= "table" then AM = _G.AliasMap end
    if type(AM) ~= "table" then return false, "AliasMap" end
    _G.AliasMap = AM

    JooxsHookLoc()

    local page = SPD.ModMenu
    if type(page) ~= "table" then
        page = {
            Key = "ModMenu",
            Text = 998001,
            UIKey = "Setting_Page_Privacy",
            Category = {},
        }
        SPD.ModMenu = page
    end
    if page.Text == nil then page.Text = 998001 end
    _G.Jooxs_SPD = SPD

    JooxsFillPage(page, AM)

    pcall(function()
        local Cat = require("client.logic.NewSetting.SettingCatalog")
        if type(Cat) == "table" then
            for i = #Cat, 1, -1 do
                if type(Cat[i]) == "table" and Cat[i].Key == "ModMenu" then
                    table.remove(Cat, i)
                end
            end
            table.insert(Cat, 1, page)
        end
    end)

    local UI = _G.UIManager
    if type(UI) == "table" and not UI._JooxsMenuHooked then
        local oldShow = UI.ShowUI
        if type(oldShow) == "function" then
            UI.ShowUI = function(config, ...)
                local args = { ... }
                local n = select("#", ...)
                pcall(function()
                    if type(config) == "table" and type(config.keyName) == "string" then
                        local lk = string.lower(config.keyName)
                        if string.find(lk, "setting_main", 1, true) and not string.find(lk, "custom", 1, true) then
                            local cat = args[1]
                            if type(cat) == "table" and type(cat[1]) == "table" and cat[1].Key then
                                local has = false
                                for _, p in ipairs(cat) do
                                    if type(p) == "table" and p.Key == "ModMenu" then has = true break end
                                end
                                if not has then
                                    local cur = page
                                    if type(_G.Jooxs_SPD) == "table" and type(_G.Jooxs_SPD.ModMenu) == "table" then
                                        cur = _G.Jooxs_SPD.ModMenu
                                    end
                                    JooxsFillPage(cur, AM)
                                    table.insert(cat, 1, cur)
                                end
                            end
                        end
                    end
                end)
                local unpack = table.unpack or unpack
                return oldShow(config, unpack(args, 1, n))
            end
            UI._JooxsMenuHooked = true
        end
    end

    _G.Jooxs_MENU_PAGE = page
    _G.Jooxs_MENU_READY = true
    return true
end

-- تشغيل الأنظمة
local function JooxsStartSystems()
    pcall(function() if _G.ESP_Init then _G.ESP_Init() end end)
    pcall(function() if _G.AIMBOT_Init then _G.AIMBOT_Init({ Start = true }) end end)
end

local function JooxsBoot()
    local ok = false
    pcall(function() ok = JooxsInstallMenu() end)
    JooxsStartSystems()
    return ok
end

_G.Jooxs_InstallMenu = JooxsInstallMenu
_G.Jooxs_Boot        = JooxsBoot
_G.Jooxs_SelfTest    = function()
    local r = {}
    r.esp_cfg    = type(_G.ESP_CFG) == "table"
    r.esp_menu   = type(_G.ESP_MENU) == "table"
    r.esp_core   = type(_G.PlayerMapMarker) == "table" and type(_G.RedBoxOverlay) == "table"
    r.esp_main   = type(_G.ESP) == "table"
    r.clearvis   = type(_G.ClearVisionV2Update) == "function"
    r.world      = type(_G.ESP_DrawThrowable) == "function" and type(_G.ESP_DrawLoot) == "function"
    r.aim_cfg    = type(_G.GTLModConfig) == "table" and type(_G.GTLModState) == "table"
    r.aim_touch  = type(_G.AimTouch) == "function"
    r.aim_pro    = type(_G.AimTouchPro) == "function"
    r.aim_auto   = type(_G.AIMBOT_ApplyAutoAim) == "function"
    r.aim_loop   = type(_G.AIMBOT_Start) == "function"
    r.menu_ready = _G.Jooxs_MENU_READY == true
    local all = true
    for k, v in pairs(r) do if not v then all = false end end
    r.allOk = all
    return r
end

-- ================= إقلاع محصّن: يعيد المحاولة بغض النظر =================
_G.Jooxs_BOOT_STATE = _G.Jooxs_BOOT_STATE or { attempts = 0, menu = false, systems = false }

local function JooxsTryBoot()
    local st = _G.Jooxs_BOOT_STATE
    st.attempts = st.attempts + 1

    -- 1) القائمة: نعيد المحاولة لحد ما تنجح (الوحدات بتصير متوفرة بعد اللودنغ)
    if not st.menu then
        local ok, res = pcall(JooxsInstallMenu)
        if not ok then res = false end
        st.menu = (res == true) or (_G.Jooxs_MENU_READY == true)
    else
        -- القائمة ركّبت بس الصفحة ممكن تنبنى من جديد => نعيد التعبئة بلا ضرر
        pcall(function()
            if _G.Jooxs_MENU_PAGE and _G.AliasMap and JooxsFillPage then
                JooxsFillPage(_G.Jooxs_MENU_PAGE, _G.AliasMap)
            end
        end)
    end

    -- 2) الأنظمة: مرة وحدة بس
    if not st.systems then
        local okS = pcall(JooxsStartSystems)
        if okS then
            st.systems = (_G.ESP_RUNNING == true) or (_G.AIMBOT_STATE and _G.AIMBOT_STATE.started) or true
        end
    end

    if st.menu and st.systems then
        _G.Jooxs_BOOT_DONE = true
    end
    return st.menu and st.systems
end

_G.Jooxs_Boot      = JooxsTryBoot
_G.Jooxs_BootRetry = JooxsTryBoot
_G.Jooxs_Status    = function()
    local st = _G.Jooxs_BOOT_STATE or {}
    return {
        attempts = st.attempts, menu = st.menu, systems = st.systems,
        done = _G.Jooxs_BOOT_DONE == true,
        menu_ready = _G.Jooxs_MENU_READY == true,
        esp = type(_G.ESP) == "table",
        aim = type(_G.AimTouch) == "function",
    }
end

-- [FIX V3] ممنوع أي تنفيذ وقت التحميل (كان يعلّق اللودنق 95-100% ويطرد من الكلاسيك/واو)
-- الإقلاع كله يستنى لحين ما نصير فعليًا داخل مباراة (IsInFightingStatus) — مو بس وجود PlayerController
if type(_G.Jooxs_InMatch) ~= "function" then
    _G.Jooxs_InMatch = function()
        local ok, r = pcall(function()
            local GS = _G.GameStatus
            if not GS then
                local okR, m = pcall(require, "client.logic.common.GameStatus")
                if okR and type(m) == "table" then GS = m end
            end
            if GS and type(GS.IsInFightingStatus) == "function" then
                return GS.IsInFightingStatus() == true
            end
            return nil
        end)
        if ok and r ~= nil then return r == true end
        -- ما توفرت؟ نرجع للشخصية المحلية (ما تكون صالحة إلا جوّا المباراة)
        local ok2, r2 = pcall(function()
            local GDP = require("GameLua.GameCore.Data.GameplayData")
            local ch = GDP and GDP.GetPlayerCharacter and GDP.GetPlayerCharacter()
            if ch == nil then return false end
            if slua and type(slua.isValid) == "function" then return slua.isValid(ch) == true end
            return true
        end)
        return ok2 and r2 == true
    end
end
_G.Jooxs_GameReady = _G.Jooxs_InMatch

-- جدولة المراقبة: AddTimerLoop خفيف جدًا (كل 1.5ث) وما يعمل شي إلا داخل المباراة
pcall(function()
    local ticker = nil
    local ok1, t1 = pcall(require, "common.time_ticker")
    if ok1 and type(t1) == "table" then ticker = t1 end
    if not ticker then
        local ok2, t2 = pcall(require, "common.timer")
        if ok2 and type(t2) == "table" then ticker = t2 end
    end
    if not ticker then ticker = _G._ticker end
    if type(ticker) ~= "table" then return end
    _G.Jooxs_TICKER = ticker

    if type(ticker.AddTimerLoop) == "function" then
        pcall(function()
            ticker.AddTimerLoop(0, function()
                local inM = _G.Jooxs_InMatch()

                -- لسا ما أقلعنا؟ ننتظر لحين الدخول الفعلي لمباراة
                if not _G.Jooxs_BOOT_DONE then
                    if not inM then return end
                    local st = _G.Jooxs_BOOT_STATE
                    if type(st) == "table" and st.attempts >= 60 then return end
                    pcall(JooxsTryBoot)
                    return
                end

                -- بعد الإقلاع: نوقف الأنظمة باللوبي/الإعدادات ونرجّعها أول ما ندخل مباراة
                if inM then
                    if _G.Jooxs_SysPaused then
                        _G.Jooxs_SysPaused = false
                        pcall(function() if _G.ESP_Start then _G.ESP_Start() end end)
                        pcall(function() if _G.AIMBOT_Start then _G.AIMBOT_Start() end end)
                    end
                else
                    if not _G.Jooxs_SysPaused then
                        _G.Jooxs_SysPaused = true
                        pcall(function() if _G.ESP_Stop then _G.ESP_Stop() end end)
                        pcall(function() if _G.AIMBOT_Stop then _G.AIMBOT_Stop() end end)
                    end
                end
            end, -1, 1.5)
        end)
    end
end)

-- ===== @J_O_7_3: الماسترات مطفية افتراضيًا (بتشغّلها من القائمة) =====
pcall(function()
    local G = _G.GTLModConfig
    if type(G) == "table" then
        G.AimTouchEnable     = false
        G.AimProEnable       = false
        G.CustomAimbot       = false
        G.CustomAimbotClose  = false
        G.Crosshair          = false
    end
    local C = _G.ESP_CFG
    if type(C) == "table" then C.Enabled = false end
end)
end)

-- ==========================================================
--  @J_O_7_3  |  ON-SCREEN FLOATING MENU  (v4)
--  ESP  /  AIMBOT   —  تشتغل بدون صفحة إعدادات اللعبة
--  كل شي محمي بـ pcall: أي فشل بويدجت ما يوقف باقي القائمة
-- ==========================================================
pcall(function()
    if _G.Jooxs_FLOAT_V4 then return end
    _G.Jooxs_FLOAT_V4 = true

    local CFG = _G.ESP_CFG
    if type(CFG) ~= "table" then return end
    local G = _G.GTLModConfig
    if type(G) ~= "table" then G = {}; _G.GTLModConfig = G end

    local f2 = _G.FVector2D or function(x, y) return { X = x or 0, Y = y or 0 } end
    local fc = _G.FLinearColor or function(r, g, b, a) return { R = r or 1, G = g or 1, B = b or 1, A = a or 1 } end
    local SlateColor = nil
    pcall(function() SlateColor = import("SlateColor") or import("/Script/SlateCore.SlateColor") end)

    local function ok(o)
        if o == nil then return false end
        if slua ~= nil and type(slua.isValid) == "function" then
            local a, b = pcall(slua.isValid, o)
            if a then return b ~= false end
        end
        -- ما في تحقق متاح => منعتبرها صالحة بدل ما نكسر القائمة
        return true
    end
    local function newOb(path, parent)
        local o = nil
        pcall(function() o = CGame:NewObjectFromPath(path, parent) end)
        if ok(o) then return o end
        return nil
    end
    local function vHide(o) if ok(o) then pcall(function() o:SetWidgetVisibility(UEnums.ESlateVisibility.Collapsed) end) end end
    local function vShow(o) if ok(o) then pcall(function() o:SetWidgetVisibility(UEnums.ESlateVisibility.Visible) end) end end
    local function vSoft(o) if ok(o) then pcall(function() o:SetWidgetVisibility(UEnums.ESlateVisibility.SelfHitTestInvisible) end) end end
    local function setTxt(t, s) if ok(t) then pcall(function() t:SetText(s) end) end end
    local function setCol(t, c)
        if not ok(t) then return end
        pcall(function()
            if SlateColor then t:SetColorAndOpacity(SlateColor(c)) else t:SetColorAndOpacity(c) end
        end)
    end
    local function setFont(t, size)
        if not ok(t) then return end
        pcall(function()
            local f = t.Font
            if f then f.Size = size or 14; t.Font = f end
        end)
    end

    local COL = {
        bg   = fc(0.05, 0.03, 0.06, 0.94),
        bar  = fc(0.13, 0.08, 0.03, 0.98),
        row  = fc(0.10, 0.07, 0.07, 0.85),
        gold = fc(1.00, 0.78, 0.18, 1.00),
        txt  = fc(1.00, 0.97, 0.90, 1.00),
        dim  = fc(0.65, 0.60, 0.55, 1.00),
        on   = fc(0.25, 0.95, 0.45, 1.00),
        off  = fc(0.62, 0.28, 0.28, 1.00),
        red  = fc(0.95, 0.20, 0.25, 1.00),
    }

    -- ---------------- canvas ----------------
    local function canvas()
        local c = nil
        pcall(function()
            local Tools = require("GameLua.Mod.BaseMod.Common.UI.InGameUITools")
            local Main = nil
            if Tools and Tools.GetMainControlBaseUI then
                Main = Tools.GetMainControlBaseUI()
            end
            if Main == nil then return end
            local names = { "CanvasPanel_0", "CanvasPanel_42", "CanvasPanel_1", "CanvasPanel" }
            for i = 1, #names do
                local o = nil
                pcall(function() o = Main[names[i]] end)
                if o ~= nil and ok(o) then c = o; return end
            end
        end)
        if ok(c) then return c end
        local PMM = _G.PlayerMapMarker
        if PMM and ok(PMM.ESPCanvas) then return PMM.ESPCanvas end
        return nil
    end

    local function childCanvas(parent, x, y, w, h, z)
        local cp = newOb("/Script/UMG.CanvasPanel", parent)
        if not ok(cp) then return nil end
        local slot = nil
        pcall(function() slot = parent:AddChildToCanvas(cp) end)
        if slot then
            pcall(function()
                slot:SetAutoSize(false)
                slot:SetPosition(f2(x, y))
                slot:SetSize(f2(w, h))
                slot:SetZOrder(z or 500)
            end)
        end
        return cp
    end

    local function box(parent, x, y, w, h, color, z)
        local b = newOb("/Script/UMG.Border", parent)
        if not ok(b) then return nil end
        pcall(function() b:SetBrushColor(color) end)
        vSoft(b)
        local slot = nil
        pcall(function() slot = parent:AddChildToCanvas(b) end)
        if slot then
            pcall(function()
                slot:SetAutoSize(false)
                slot:SetPosition(f2(x, y))
                slot:SetSize(f2(w, h))
                slot:SetZOrder(z or 0)
            end)
        end
        return b
    end

    local function txt(parent, s, x, y, size, color, z, ax, ay)
        local t = newOb("/Script/UMG.TextBlock", parent)
        if not ok(t) then return nil end
        setTxt(t, s)
        setCol(t, color)
        setFont(t, size)
        vSoft(t)
        local slot = nil
        pcall(function() slot = parent:AddChildToCanvas(t) end)
        if slot then
            pcall(function()
                slot:SetAutoSize(true)
                slot:SetAlignment(f2(ax or 0, ay or 0.5))
                slot:SetPosition(f2(x, y))
                slot:SetZOrder(z or 100)
            end)
        end
        return t
    end

    local function tap(parent, x, y, w, h, fn, z)
        local btn = newOb("/Script/UMG.Button", parent)
        if not ok(btn) then return nil end
        pcall(function() btn:SetColorAndOpacity(fc(0, 0, 0, 0.02)) end)
        vShow(btn)
        local slot = nil
        pcall(function() slot = parent:AddChildToCanvas(btn) end)
        if slot then
            pcall(function()
                slot:SetAutoSize(false)
                slot:SetPosition(f2(x, y))
                slot:SetSize(f2(w, h))
                slot:SetZOrder(z or 900)
            end)
        end
        if fn then
            pcall(function()
                if btn.OnClicked then btn.OnClicked:Add(function() pcall(fn) end) end
            end)
        end
        return btn
    end

    -- ---------------- actions ----------------
    local function espSet(k, v)
        CFG[k] = v
        pcall(function()
            if _G.ESP_Set then _G.ESP_Set(k, v) return end
        end)
        pcall(function() if _G.ESP_Apply then _G.ESP_Apply() end end)
    end

    local function aimSync()
        pcall(function()
            local on = G.AimTouchEnable or G.AimProEnable or G.CustomAimbot or G.CustomAimbotClose
            if on then
                if _G.AIMBOT_Start then _G.AIMBOT_Start() end
            else
                if _G.AIMBOT_Stop then _G.AIMBOT_Stop() end
            end
        end)
    end

    -- ---------------- layout ----------------
    local PW      = 440
    local HEAD_H  = 34
    local TAB_H   = 38
    local ROW_H   = 36
    local BODY_Y  = HEAD_H + TAB_H + 4
    local MAXROWS = 11
    local PH      = BODY_Y + MAXROWS * ROW_H + 8

    local panel, openBtn, built = nil, nil, false
    local buildCvs = nil
    local ROWS = {}
    local TAB_LBL = { ESP = nil, AIMBOT = nil }
    local curTab = "ESP"

    local function refreshRow(r)
        if r.act then
            setTxt(r.val, "RUN ›")
            setCol(r.val, COL.gold)
            return
        end
        local v = false
        pcall(function() v = r.get() and true or false end)
        setTxt(r.val, v and "ON" or "OFF")
        setCol(r.val, v and COL.on or COL.off)
        setCol(r.lbl, v and COL.txt or COL.dim)
    end

    local function addRow(tab, idx, label, getter, setter, action)
        local y = BODY_Y + (idx - 1) * ROW_H
        local r = { tab = tab, idx = idx, get = getter, set = setter, act = action }
        r.bg  = box(panel, 6, y, PW - 12, ROW_H - 4, COL.row, 10)
        r.lbl = txt(panel, label, 16, y + (ROW_H - 4) / 2, 14, COL.txt, 20, 0, 0.5)
        r.val = txt(panel, "OFF", PW - 26, y + (ROW_H - 4) / 2, 14, COL.off, 20, 1, 0.5)
        r.btn = tap(panel, PW - 175, y, 165, ROW_H - 4, function()
            pcall(function()
                if r.act then r.act() return end
                local cur = false
                pcall(function() cur = r.get() and true or false end)
                r.set(not cur)
            end)
            refreshRow(r)
        end, 800)
        ROWS[#ROWS + 1] = r
        return r
    end

    local function showTab(tab)
        curTab = tab
        for i = 1, #ROWS do
            local r = ROWS[i]
            local on = (r.tab == tab)
            local function sv(o)
                if not ok(o) then return end
                if on then vSoft(o) else vHide(o) end
            end
            sv(r.bg); sv(r.lbl); sv(r.val)
            if ok(r.btn) then
                if on then vShow(r.btn) else vHide(r.btn) end
            end
        end
        for k, lab in pairs(TAB_LBL) do
            setCol(lab, (k == tab) and COL.gold or COL.dim)
        end
    end

    local function build()
        if built then return true end
        local cvs = canvas()
        if not cvs then return false end

        ROWS = {}
        TAB_LBL = { ESP = nil, AIMBOT = nil }
        buildCvs = cvs

        panel = childCanvas(cvs, 16, 78, PW, PH, 30000)
        if not ok(panel) then panel = nil; return false end
        vShow(panel)

        box(panel, 0, 0, PW, PH, COL.bg, 1)
        box(panel, 0, 0, PW, HEAD_H, COL.bar, 2)
        box(panel, 0, HEAD_H, PW, 2, COL.gold, 3)
        txt(panel, "@J_O_7_3  |  MOD MENU", 14, HEAD_H / 2, 16, COL.gold, 5, 0, 0.5)
        txt(panel, "X", PW - 22, HEAD_H / 2, 18, COL.red, 6, 0.5, 0.5)
        tap(panel, PW - 48, 0, 48, HEAD_H, function()
            vHide(panel)
            if ok(openBtn) then vShow(openBtn) end
        end, 900)

        -- tabs
        local tw = PW / 2
        box(panel, 0, HEAD_H + 2, tw, TAB_H, COL.row, 4)
        box(panel, tw, HEAD_H + 2, tw, TAB_H, COL.row, 4)
        TAB_LBL.ESP    = txt(panel, "ESP",     tw / 2, HEAD_H + 2 + TAB_H / 2, 15, COL.gold, 6, 0.5, 0.5)
        TAB_LBL.AIMBOT = txt(panel, "AIMBOT",  tw * 1.5, HEAD_H + 2 + TAB_H / 2, 15, COL.dim, 6, 0.5, 0.5)
        tap(panel, 0, HEAD_H + 2, tw, TAB_H, function() showTab("ESP") end, 900)
        tap(panel, tw, HEAD_H + 2, tw, TAB_H, function() showTab("AIMBOT") end, 900)

        -- ESP rows
        addRow("ESP", 1,  "ESP MASTER",        function() return CFG.Enabled end,        function(v) espSet("Enabled", v) end)
        addRow("ESP", 2,  "PLAYER NAME",       function() return CFG.ShowName end,       function(v) espSet("ShowName", v) end)
        addRow("ESP", 3,  "DISTANCE",          function() return CFG.ShowDistance end,   function(v) espSet("ShowDistance", v) end)
        addRow("ESP", 4,  "HEALTH BAR",        function() return CFG.ShowHealthBar end,  function(v) espSet("ShowHealthBar", v) end)
        addRow("ESP", 5,  "SNAPLINE",          function() return CFG.ShowSnapline end,   function(v) espSet("ShowSnapline", v) end)
        addRow("ESP", 6,  "CORNER BOX",        function() return CFG.CornerBox end,      function(v) espSet("CornerBox", v) end)
        addRow("ESP", 7,  "CLEAR VISION",      function() return CFG.ClearVision end,    function(v) espSet("ClearVision", v) end)
        addRow("ESP", 8,  "VEHICLES",          function() return CFG.Vehicle end,        function(v) espSet("Vehicle", v) end)
        addRow("ESP", 9,  "LOOT / ITEMS",      function() return CFG.Loot end,           function(v) espSet("Loot", v) end)
        addRow("ESP", 10, "ENEMY COUNT",       function() return CFG.EnemyCount end,     function(v) espSet("EnemyCount", v) end)
        addRow("ESP", 11, "PLAYER COUNTER",    function() return CFG.ShowPlayerCount end,function(v) espSet("ShowPlayerCount", v) end)

        -- AIMBOT rows
        addRow("AIMBOT", 1, "TOUCH AIMBOT",    function() return G.AimTouchEnable end,    function(v) G.AimTouchEnable = v; aimSync() end)
        addRow("AIMBOT", 2, "AIMBOT PRO",      function() return G.AimProEnable end,      function(v) G.AimProEnable = v; aimSync() end)
        addRow("AIMBOT", 3, "HIPFIRE AIMBOT",  function() return G.AimTouchHipfire end,   function(v) G.AimTouchHipfire = v; aimSync() end)
        addRow("AIMBOT", 4, "SCOPED AIMBOT",   function() return G.AimTouchScopeAll end,  function(v) G.AimTouchScopeAll = v; aimSync() end)
        addRow("AIMBOT", 5, "SNIPER AIMBOT",   function() return G.AimTouchScopeSniper end,function(v) G.AimTouchScopeSniper = v; aimSync() end)
        addRow("AIMBOT", 6, "SHOTGUN AIMBOT",  function() return G.AimTouchSG end,        function(v) G.AimTouchSG = v; aimSync() end)
        addRow("AIMBOT", 7, "AIM ASSIST FAR",  function() return G.CustomAimbot end,      function(v) G.CustomAimbot = v; aimSync() end)
        addRow("AIMBOT", 8, "AIM ASSIST CQC",  function() return G.CustomAimbotClose end, function(v) G.CustomAimbotClose = v; aimSync() end)
        addRow("AIMBOT", 9, "SMALL CROSSHAIR", function() return G.Crosshair end,        function(v) G.Crosshair = v; aimSync() end)


        -- open button (لما تسكر القائمة)
        openBtn = childCanvas(cvs, 16, 74, 122, 34, 30001)
        if ok(openBtn) then
            box(openBtn, 0, 0, 122, 34, COL.bar, 1)
            box(openBtn, 0, 32, 122, 2, COL.gold, 2)
            txt(openBtn, "@J_O_7_3 MENU", 61, 16, 13, COL.gold, 3, 0.5, 0.5)
            tap(openBtn, 0, 0, 122, 34, function()
                vShow(panel)
                vHide(openBtn)
            end, 900)
            vHide(openBtn)
        end

        for i = 1, #ROWS do refreshRow(ROWS[i]) end
        showTab("ESP")
        built = true
        _G.Jooxs_FLOAT_BUILT_V4 = true
        return true
    end

    _G.Jooxs_FloatOpen   = function() if not built then build() end; vShow(panel); vHide(openBtn) end
    _G.Jooxs_FloatClose  = function() vHide(panel); vShow(openBtn) end

    -- ---------------- loop ----------------
    local steps = 0
    local function loop()
        steps = steps + 1
        -- [FIX V3] ما نبني ولا نلمس ويدجت إلا داخل مباراة
        if type(_G.Jooxs_InMatch) == "function" and not _G.Jooxs_InMatch() then return end
        if not built then
            -- [FIX] نجرّب نبني بس إذا الكانفس جاهز (بلا ما نكبّر الذاكرة وقت اللودنق)
            if steps % 6 == 1 then
                if type(_G.Jooxs_GameReady) == "function" and not _G.Jooxs_GameReady() then return end
                pcall(build)
            end
            return
        end
        -- لو الكانفس تغيّر (لوبي <-> ماتش) أو الويدجت انكسر => نعيد البناء
        do
            local cvsNow = canvas()
            local gone = not ok(panel)
            local moved = false
            if cvsNow ~= nil and buildCvs ~= nil then
                local okCmp, same = pcall(rawequal, cvsNow, buildCvs)
                if okCmp and not same then moved = true end
            end
            if gone or moved then
                built = false
                panel = nil
                buildCvs = nil
                _G.Jooxs_FLOAT_BUILT_V4 = false
                return
            end
        end
        for i = 1, #ROWS do
            if ROWS[i].tab == curTab then pcall(refreshRow, ROWS[i]) end
        end
    end

    local ticker = nil
    pcall(function() ticker = require("common.time_ticker") end)
    if not (type(ticker) == "table" and ticker.AddTimerLoop) then
        ticker = _G.Jooxs_TICKER or _G._ticker
    end
    if type(ticker) == "table" and ticker.AddTimerLoop then
        pcall(function() ticker.AddTimerLoop(0, loop, -1, 0.4) end)
    else
        pcall(function()
            local t = require("timer")
            if t and t.SetGameTimer then t.SetGameTimer(0.4, true, loop) end
        end)
    end
    -- [FIX] ما نشغّل loop فورًا وقت التحميل — المجدول بكفي
end)


-- ================= WATERMARK BLOCK (WM v2) =================
pcall(function()
-- ==========================================
-- [Jooxs MOD] WATERMARK + DUNGCU OVERLAY PERMANENT
-- Rainbow RGB real-time + Anti-ESP-Clear Shield
-- v2: يعيد بناء نفسه كل ما يتبدّل الكانفس، ويشتغل حتى لو السكربت انعاد تحميله
-- ==========================================

local __TOK = tostring({}) .. ":" .. tostring(os.clock())
_G.__JOOXS_WM_TOKEN = __TOK

local CFG = {
    TEXT           = "https://t.me/PhantomX273 -- @J_O_7_3",
    PHONE_UI_TEXT  = "@J_O_7_3",
    FONT_SIZE      = 24,
    FONT_FACE      = "Bold",
    COLOR_SPEED    = 0.8,
    OFFSET_Y       = 80,
    Z_ORDER        = 60000,
    RENDER_SCALE   = 1.0,
    TICK_INTERVAL  = 0.4,
    COLOR_INTERVAL = 0.05,
}

local WM = _G.__JOOXS_WM_STATE
if type(WM) ~= "table" then WM = {} end
WM.Widget      = nil
WM.Slot        = nil
WM.Parent      = nil
WM.PhoneWidget = nil
_G.__JOOXS_WM_STATE = WM

-- ============================================
-- أدوات مساعدة (بدون أي اعتماد على slua إلزاميًا)
-- ============================================
local function IV(o)
    if o == nil then return false end
    local ok, r = pcall(function()
        if slua and type(slua.isValid) == "function" then return slua.isValid(o) end
        if Game and type(Game.IsValid) == "function" then return Game:IsValid(o) end
        return true
    end)
    if ok then return r ~= false end
    return true
end

local function imp(n)
    local ok, c = pcall(function() return import(n) end)
    if ok and c then return c end
    return nil
end

local V2C = _G.FVector2D or imp("Vector2D")
local LCC = _G.FLinearColor or imp("LinearColor")
local SCC = imp("SlateColor") or imp("/Script/SlateCore.SlateColor")

local function V2(x, y)
    if V2C then
        local ok, v = pcall(V2C, x, y)
        if ok and v then return v end
    end
    return { X = x, Y = y }
end

local function SafeVis(v)
    local E = UEnums and UEnums.ESlateVisibility
    if E and E[v] ~= nil then return E[v] end
    if v == "Collapsed" then return 2 end
    if v == "Visible" then return 0 end
    return 5
end

-- ============================================
-- 🌈 لون Rainbow حسب الوقت
-- ============================================
local function rainbowColor()
    local base = os.clock() * CFG.COLOR_SPEED
    local r = math.sin(base) * 0.5 + 0.5
    local g = math.sin(base + 2.0943951) * 0.5 + 0.5
    local b = math.sin(base + 4.1887902) * 0.5 + 0.5
    if LCC then
        local ok, lc = pcall(LCC, r, g, b, 1.0)
        if ok and lc then return lc end
    end
    return { R = r, G = g, B = b, A = 1.0 }
end

local function paint(w)
    if not IV(w) then return end
    local lc = rainbowColor()
    local ok = pcall(function()
        if SCC then w:SetColorAndOpacity(SCC(lc)) else w:SetColorAndOpacity(lc) end
    end)
    if not ok then
        pcall(function() w:SetColorAndOpacity(lc) end)
    end
end

-- ============================================
-- 🖥️ الكانفس الحالي
-- ============================================
local function getCanvas()
    local c = nil
    pcall(function()
        local T = require("GameLua.Mod.BaseMod.Common.UI.InGameUITools")
        local M = nil
        if T and T.GetMainControlBaseUI then M = T.GetMainControlBaseUI() end
        if M ~= nil and IV(M) then
            local names = { "CanvasPanel_0", "CanvasPanel_42", "CanvasPanel_1", "CanvasPanel" }
            for i = 1, #names do
                local o = nil
                pcall(function() o = M[names[i]] end)
                if IV(o) then c = o; return end
            end
        end
    end)
    if IV(c) then return c end

    local PMM = _G.PlayerMapMarker
    if PMM and type(PMM) == "table" then
        if IV(PMM.ESPCanvas) then return PMM.ESPCanvas end
        pcall(function() if PMM.InitESPCanvas then PMM.InitESPCanvas() end end)
        if IV(PMM.ESPCanvas) then return PMM.ESPCanvas end
    end
    return nil
end

-- ============================================
-- 🎯 موقع النص: تحت نقطة بداية الـ Snap (وسط الشاشة فوق) + OFFEST
-- ============================================
local function position()
    local x, y = nil, nil
    pcall(function()
        local PMM = _G.PlayerMapMarker
        if not (PMM and type(PMM) == "table") then return end
        local PC = PMM.GetMyPlayerController and PMM.GetMyPlayerController()
        if not IV(PC) then return end
        if PMM.GetSnapLineStartPos then
            local fx, fy = PMM.GetSnapLineStartPos(PC)
            if fx and fy then
                x = fx
                y = fy + CFG.OFFSET_Y
                return
            end
        end
    end)
    if x == nil then
        local vw, vh = 1920, 1080
        pcall(function()
            local PMM = _G.PlayerMapMarker
            local PC = PMM and PMM.GetMyPlayerController and PMM.GetMyPlayerController()
            if IV(PC) and PC.GetViewportSize then
                local v = V2(0, 0)
                PC:GetViewportSize(v)
                if v and v.X and v.X > 100 then vw, vh = v.X, v.Y end
            end
        end)
        x, y = vw * 0.5, 90
    end
    return x, y
end

-- ============================================
-- 🧹 تنظيف
-- ============================================
local function destroyWidget()
    local w = WM.Widget
    if w ~= nil and IV(w) then
        pcall(function() w:RemoveFromParent() end)
        pcall(function() w:ConditionalBeginDestroy() end)
    end
    WM.Widget = nil
    WM.Slot   = nil
    WM.Parent = nil
end

-- ============================================
-- 🎯 إنشاء الـ Overlay
-- ============================================
local function build()
    local cvs = getCanvas()
    if not cvs then return false end

    local txtTitle = nil
    pcall(function()
        txtTitle = CGame:NewObjectFromPath("/Script/UMG.TextBlock", cvs)
    end)
    if not IV(txtTitle) then return false end

    pcall(function() txtTitle:SetText(CFG.TEXT) end)
    paint(txtTitle)

    pcall(function()
        local font = txtTitle.Font
        if font then
            font.Size = CFG.FONT_SIZE
            font.TypefaceFontName = CFG.FONT_FACE
            txtTitle.Font = font
        end
    end)

    pcall(function()
        txtTitle:SetRenderScale(V2(CFG.RENDER_SCALE, CFG.RENDER_SCALE))
        txtTitle:SetRenderTransformPivot(V2(0.5, 0.5))
        txtTitle:SetWidgetVisibility(SafeVis("SelfHitTestInvisible"))
    end)

    local txtSlot = nil
    pcall(function() txtSlot = cvs:AddChildToCanvas(txtTitle) end)
    if txtSlot ~= nil then
        pcall(function()
            txtSlot:SetAutoSize(true)
            txtSlot:SetAlignment(V2(0.5, 0.0))
            txtSlot:SetZOrder(CFG.Z_ORDER)
        end)
        WM.Slot = txtSlot
    end

    WM.Widget = txtTitle
    WM.Parent = cvs

    local px, py = position()
    if px ~= nil and WM.Slot ~= nil and IV(WM.Slot) then
        pcall(function() WM.Slot:SetPosition(V2(px, py)) end)
    end
    return true
end

-- ============================================
-- 🔄 tick (كل 0.4 ثانية)
-- ============================================
local function installShield()
    local PMM = _G.PlayerMapMarker
    if type(PMM) ~= "table" then return false end
    if PMM.__JOOXS_WM_SHIELD then return true end
    local old = PMM.IsOurESPWidget
    PMM.IsOurESPWidget = function(w)
        local st = _G.__JOOXS_WM_STATE
        if type(st) == "table" then
            if st.Widget ~= nil and w == st.Widget then return false end
            if st.PhoneWidget ~= nil and w == st.PhoneWidget then return false end
        end
        if _G.FovCircleOverlay and _G.FovCircleOverlay.Container and w == _G.FovCircleOverlay.Container then
            return false
        end
        if type(old) == "function" then
            local ok, r = pcall(old, w)
            if ok then return r end
        end
        return false
    end
    PMM.__JOOXS_WM_SHIELD = true
    return true
end

local function inMatch()
    local f = _G.Jooxs_InMatch
    if type(f) == "function" then
        local ok, r = pcall(f)
        if ok and r ~= nil then return r == true end
    end
    return true
end

local function tick()
    if _G.__JOOXS_WM_TOKEN ~= __TOK then return end
    installShield()

    if not inMatch() then
        if WM.Widget ~= nil and IV(WM.Widget) then
            pcall(function() WM.Widget:SetWidgetVisibility(SafeVis("Collapsed")) end)
        end
        return
    end

    local cvs = getCanvas()
    if not cvs then return end

    local sameParent = (WM.Parent ~= nil) and pcall(rawequal, WM.Parent, cvs)
    if WM.Widget ~= nil and IV(WM.Widget) and sameParent then
        pcall(function() WM.Widget:SetWidgetVisibility(SafeVis("SelfHitTestInvisible")) end)
        paint(WM.Widget)
        local px, py = position()
        if px ~= nil and WM.Slot ~= nil and IV(WM.Slot) then
            pcall(function() WM.Slot:SetPosition(V2(px, py)) end)
        end
        return
    end

    if WM.Widget ~= nil then destroyWidget() end
    pcall(build)
end

_G.KHALED_DungCu_Tick = function()
    if _G.__JOOXS_WM_TOKEN ~= __TOK then return end
    pcall(tick)
end

-- ============================================
-- 🛡️ كاشف الـ UpdateArtQualityUI (نص الهاتف @J_O_7_3)
-- ============================================
pcall(function()
    local okReq, IPS = pcall(require, "GameLua.Mod.Library.Client.UI.IngamePhoneStateUI")
    if not okReq or not IPS or not IPS.__inner_impl then return end

    local impl = IPS.__inner_impl
    if impl.__JOOXS_WM_PATCHED == __TOK then return end

    local old_UpdateArtQualityUI = impl.UpdateArtQualityUI

    impl.UpdateArtQualityUI = function(self, ...)
        if type(old_UpdateArtQualityUI) == "function" then
            pcall(old_UpdateArtQualityUI, self, ...)
        end
        local ok2, tb = pcall(function()
            return self and self.UIRoot and self.UIRoot.TextBlock_quality
        end)
        if ok2 and tb ~= nil and IV(tb) then
            WM.PhoneWidget = tb
            pcall(function() tb:SetText(CFG.PHONE_UI_TEXT) end)
            paint(tb)
        end
    end

    impl.__JOOXS_WM_PATCHED = __TOK
end)

-- ============================================
-- 🔁 تسجيل المؤقتات (كل تحميل يسجّل من جديد — مو محكوم بفلاغ ثابت)
-- ============================================
local function startTimers()
    local ticker = nil
    pcall(function() ticker = require("common.time_ticker") end)
    if not (type(ticker) == "table" and type(ticker.AddTimerLoop) == "function") then
        ticker = _G.Jooxs_TICKER or _G._ticker
    end
    if type(ticker) == "table" and type(ticker.AddTimerLoop) == "function" then
        pcall(function()
            ticker.AddTimerLoop(0, function()
                if _G.__JOOXS_WM_TOKEN ~= __TOK then return end
                pcall(tick)
            end, -1, CFG.TICK_INTERVAL)

            ticker.AddTimerLoop(0, function()
                if _G.__JOOXS_WM_TOKEN ~= __TOK then return end
                if WM.Widget ~= nil and IV(WM.Widget) then paint(WM.Widget) end
                if WM.PhoneWidget ~= nil and IV(WM.PhoneWidget) then paint(WM.PhoneWidget) end
            end, -1, CFG.COLOR_INTERVAL)
        end)
        return true
    end

    pcall(function()
        local t = require("timer")
        if t and t.SetGameTimer then
            t.SetGameTimer(CFG.TICK_INTERVAL, true, function()
                if _G.__JOOXS_WM_TOKEN ~= __TOK then return end
                pcall(tick)
            end)
        end
    end)
    return false
end

startTimers()
pcall(tick)

end)
-- ================ END WATERMARK BLOCK ================

-- ============ END @J_O_7_3 ESP + AIMBOT ============
local CCharacterBase = require("GameLua.GameCore.Framework.CharacterBase")
local CBRPlayerCharacterBase = class(CCharacterBase, nil, BRPlayerCharacterBase)
return require("combine_class").DeclareFeature(CBRPlayerCharacterBase, {
  {
    SkyTransition = "GameLua.Mod.BaseMod.Gameplay.Feature.SkyControl.PlayerCharacterSkyTransitionFeature"
  },
  {
    CarryDeadBoxFeature = "GameLua.Mod.Library.GamePlay.Feature.CarryDeadBoxFeature"
  },
  {
    SpecialSuitFeature = "GameLua.Mod.Library.GamePlay.Feature.SpecialSuitFeature"
  },
  {
    TeleportPawnFeature = "GameLua.Mod.Library.GamePlay.Feature.TeleportPawnFeature"
  },
  {
    LifterControl = "GameLua.Mod.BaseMod.Gameplay.Feature.Player.CharacterLifterControlFeature"
  },
  {
    FinalKillEffect = "GameLua.Mod.BaseMod.Gameplay.Feature.Player.PlayerCharacterFinalKillEffectFeature"
  },
  {
    CampFeature = "GameLua.Mod.BaseMod.GamePlay.Feature.Camp.PlayerCharacterCampFeature"
  },
  {
    BuildSkateFeature = "GameLua.Mod.BaseMod.GamePlay.Feature.PlayerCharacterBuildVehicleFeature"
  },
  {
    CommonBornlandTransformFeature = "GameLua.Mod.BaseMod.GamePlay.Feature.HeroPropFeature.CommonBornlandTransformFeature"
  },
  {
    ParachuteFormation = "GameLua.Mod.BaseMod.GamePlay.Feature.ParachuteFormationFeature"
  },
  {
    SpiderSenseFootprintFeature = "GameLua.Mod.Library.GamePlay.Feature.SpiderSenseFootprintFeature"
  },
  {
    GeneralShowSpotFeature = "GameLua.Mod.BRMod.Gameplay.Feature.PlayerCharacterGeneralShowSpotFeature"
  }
}, "BRPlayerCharacterBase")