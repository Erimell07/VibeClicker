#Requires AutoHotkey v2.0

; VibeClicker 1.0.0
; ==========================================

SetKeyDelay(-1, -1)
SetMouseDelay(-1)
SetDefaultMouseSpeed(0)

SetTimer(AutoSave, 30000)		; Autosave, other save-timers at line 280

global profiles := []          	; These are the tabs, old name kept as-is
global mainGui, tabCtrl
global activeInputHook := ""
global activeRecordingProfile := ""
global HoldDelayToggle
global Stats := {presses: 0, saved: 0}

global HoldAutoPercent := 0.5
global HoldAutoMaxMs := 100
global HoldTimeAuto := [true, true, true]    ; Auto on/off for Loop, Duration, Hold
global HoldTimeValues := ["25", "25", "25"]    ; manual hold time (ms) for Loop, Duration, Hold
Hotkey("~Escape", OnHotkeyTrigger.Bind("StopKey"), "On")	; Escape will always work to stop it from playing

global HoldStartDelayMs := 150

; Profile feature (saved settings). Named "Preset" in the code so it is not
; confused with the tab variables called "profile(s)" above.
; ==========================================
global PresetFile := A_ScriptDir . "\VibeClicker.ini"
global PresetMetaSection := "_VibeClicker"     ; internal INI section (remembers last used profile)
global CurrentPreset := ""
global PresetDrop, PresetSaveBtn, PresetNewBtn, PresetDeleteBtn

global HotkeyActions := ["TabOneKey", "TabTwoKey", "TabThreeKey", "PlayKey", "RecordKey", "StopKey"]

global ShowNameHotkeys := Map(
    "TabOneKey",   "Tab 1",
    "TabTwoKey",   "Tab 2",
    "TabThreeKey", "Tab 3",
    "PlayKey",     "Play",
    "RecordKey",   "Record",
    "StopKey",     "Stop"
)
global Hotkeys := Map(			; Default Hotkeys
    "TabOneKey",   "",
    "TabTwoKey",   "",
    "TabThreeKey", "",
    "PlayKey",     "F4",
    "RecordKey",   "",
    "StopKey",     ""
)

CleanUpMouseHooks() {
    try Hotkey("~*LButton", "Off")
    try Hotkey("~*RButton", "Off")
    try Hotkey("~*MButton", "Off")
    try Hotkey("~*XButton1", "Off")
    try Hotkey("~*XButton2", "Off")
}

global frequency := 0
DllCall("QueryPerformanceFrequency", "Int64*", &frequency)

class TabProfile {
    index := 1
    recording := false
    playing := false
    recordedType := ""
    recordedKey := ""

    recordButton := ""
    playButton := ""
    stopButton := ""
    recordedText := ""
    intervalEdit := ""
    modeDrop := ""
    amountEdit := ""
    statusText := ""
}

; Tabs & GUI
;==========================================
mainGui := Gui(, "VibeClicker")
mainGui.SetFont("s10", "Segoe UI")

; Profile bar (above the tabs)
PresetDrop := mainGui.AddDropDownList("x10 y10 w105 r8", [])
PresetDrop.OnEvent("Change", OnPresetSelected)

PresetSaveBtn := mainGui.AddButton("x120 y9 w45 h25", "Save")
PresetSaveBtn.OnEvent("Click", OnPresetSave)
PresetSaveBtn.OnEvent("Click", IfSaveWhileNoPreset)

IfSaveWhileNoPreset(*) {
	if (CurrentPreset == "") {
		OnPresetNew()
		return
	}
}

PresetNewBtn := mainGui.AddButton("x168 y9 w45 h25", "New")
PresetNewBtn.OnEvent("Click", OnPresetNew)

PresetDeleteBtn := mainGui.AddButton("x216 y9 w54 h25", "Delete")
PresetDeleteBtn.OnEvent("Click", OnPresetDelete)

tabCtrl := mainGui.AddTab3("x10 y50 w260 h360", ["Tab 1", "Tab 2", "Tab 3", "Settings"])
tabCtrl.Value := 1

Loop 3 {
    idx := A_Index
    tabCtrl.UseTab(idx)

    prof := TabProfile()
    prof.index := idx
    profiles.Push(prof)

    prof.recordButton := mainGui.AddButton("x25 y85 w105 h30", "Record (" . Hotkeys["RecordKey"] . ")")
    prof.recordButton.OnEvent("Click", (*) => StartRecording())

    prof.playButton := mainGui.AddButton("x150 y85 w105 h30", "Play (" . Hotkeys["PlayKey"] . ")")
    prof.playButton.OnEvent("Click", (*) => StartPlayback())

    prof.stopButton := mainGui.AddButton("x25 y125 w230 h30", "Stop (Escape, " . Hotkeys["StopKey"] . ")")
    prof.stopButton.OnEvent("Click", (*) => StopAll())

    prof.recordedText := mainGui.AddText("x25 y165 w230 Center", "Recorded: Nothing")
	
	mainGui.AddText("x25 y190", "Output Mode:")
	prof.outputMode := mainGui.AddDropDownList("x115 y190 w60", ["Click", "Hold"])
	prof.outputMode.Value := 1
	prof.outputMode.OnEvent("Change", UpdateOutputMode)
	prof.outputMode.OnEvent("Change", EnableSaveButton)

    prof.intervalLabel := mainGui.AddText("x25 y220 w90", "Interval (ms):")
    prof.intervalEdit := mainGui.AddEdit("x115 y220 w70 Number", "50")
    prof.intervalEdit.OnEvent("Change", CheckHoldTimeWarning)
	prof.intervalEdit.OnEvent("Change", EnableSaveButton)

    prof.modeDropLabel := mainGui.AddText("x25 y255", "Playback:")
    prof.modeDrop := mainGui.AddDropDownList("x115 y255 w120", ["Loop", "Duration", "Hold"])
    prof.modeDrop.Value := 3
    prof.modeDrop.OnEvent("Change", UpdateAllAmountUnitLabels)
    prof.modeDrop.OnEvent("Change", CheckHoldTimeWarning.Bind(prof))
	prof.modeDrop.OnEvent("Change", EnableSaveButton)

    prof.AmountUnitLabel := mainGui.AddText("x25 y290 w90", "Amount:")
    prof.amountEdit := mainGui.AddEdit("x115 y290 w70 Number", "10")
	prof.amountEdit.OnEvent("Change", EnableSaveButton)
	
	prof.HoldDelayToggle := mainGui.AddCheckbox("x25 y290", " Delay after first press")
	prof.HoldDelayToggle.OnEvent("Click", EnableSaveButton)

    prof.LowIntervalWarning := mainGui.AddText("x25 y320 w230 Center cRed", "")
	
	prof.OutputHoldAmountLabel := mainGui.AddText("x25 y220 w90", "Amount:")
	prof.OutputHoldAmountEdit := mainGui.AddEdit("x115 y220 w70 Number", "500")
	prof.OutputHoldAmountEdit.OnEvent("Change", EnableSaveButton)
	prof.OutputHoldAmountUnitLabel := mainGui.AddText("x25 y255", "Unit:")
	prof.OutputHoldAmountUnit := mainGui.AddDropDownList("x115 y255 w125", ["Milliseconds (ms)", "Seconds (sec)", "Minutes (min)"])
	prof.OutputHoldAmountUnit.Value := 1
	prof.OutputHoldAmountUnit.OnEvent("Change", EnableSaveButton)

    prof.statusText := mainGui.AddText("x25 y340 w230 Center", "Status: Ready")

    prof.tabHotkeysText := mainGui.AddText("x25 y380 w230 Center",
        "Tab Hotkeys: " . Hotkeys["TabOneKey"] . ", " . Hotkeys["TabTwoKey"] . ", " . Hotkeys["TabThreeKey"]
    )
}

; Settings Tab:
tabCtrl.UseTab(4)
PressCounterText := mainGui.AddText("x25 y350 w180", "Presses: 0")

mainGui.AddText("x25 y85", "Hold time")
HoldTimeDrop := mainGui.AddDropDownList("x90 y85 w60", ["Loop:", "Duration:", "Hold:"])
HoldTimeDrop.Value := 1
HoldTimeDrop.OnEvent("Change", UpdateHoldTimeControls)

HoldTimeEdit := mainGui.AddEdit("x155 y85 w45 h25 Number", HoldTimeValues[1])
HoldTimeEdit.OnEvent("Change", OnHoldTimeEdited)
HoldTimeEdit.OnEvent("Change", CheckHoldTimeWarning)
HoldTimeEdit.OnEvent("Change", EnableSaveButton)

HoldTimeModeBtn := mainGui.AddButton("x205 y85 w50 h25", "Auto")
HoldTimeModeBtn.OnEvent("Click", ToggleHoldTimeAuto)
HoldTimeModeBtn.OnEvent("Click", EnableSaveButton)

mainGui.AddText("x25 y120", "Rebind")
mainGui.AddText("x25 y+0", "hotkeys:")

DisableToolTips := mainGui.AddCheckbox("x25 y170", "Disable all Tooltips")
DisableToolTips.OnEvent("Click", EnableSaveButton)

AlwaysOnTop := mainGui.AddCheckbox("x25 y+5", "Always on top")
AlwaysOnTop.OnEvent("Click", AlwaysOnTopToggle)
AlwaysOnTop.OnEvent("Click", EnableSaveButton)

WarningPopup := mainGui.AddCheckbox("x25 y+5", "Disable startup message")
WarningPopup.OnEvent("Click", OnStartupNoticeToggle)

mainGui.AddText("x25 y245", "Duration unit:")
DurationUnit := mainGui.AddDropDownList("x130 y245 w125", ["Seconds (sec)", "Minutes (min)", "Hours (h)"])
DurationUnit.Value := 1
DurationUnit.OnEvent("Change", UpdateAllAmountUnitLabels)
DurationUnit.OnEvent("Change", EnableSaveButton)

mainGui.AddText("x25 y275", "Interval unit:")
IntervalUnit := mainGui.AddDropDownList("x130 y275 w125", ["Milliseconds (ms)", "Seconds (sec)", "Minutes (min)"])
IntervalUnit.Value := 1
IntervalUnit.OnEvent("Change", UpdateAllIntervalLabels)
IntervalUnit.OnEvent("Change", EnableSaveButton)

; Updating
;==========================================
UpdateAllHotkeyDisplays() {
    global profiles, Hotkeys

    if (IsSet(profiles) && profiles) {
        for prof in profiles {
            if (HasProp(prof, "tabHotkeysText") && prof.tabHotkeysText) {
                prof.tabHotkeysText.Text := "Tab Hotkeys: "
                    . Hotkeys["TabOneKey"] . ", "
                    . Hotkeys["TabTwoKey"] . ", "
                    . Hotkeys["TabThreeKey"]
            }
            if (!prof.recording && HasProp(prof, "recordButton") && prof.recordButton) {
                prof.recordButton.Text := "Record (" . Hotkeys["RecordKey"] . ")"
            }

            if (HasProp(prof, "playButton") && prof.playButton) {
                prof.playButton.Text := "Play (" . Hotkeys["PlayKey"] . ")"
            }

            if (HasProp(prof, "stopButton") && prof.stopButton) {
                prof.stopButton.Text := "Stop (Escape, " . Hotkeys["StopKey"] . ")"
            }
        }
    }
}
UpdateAllIntervalLabels(*) {
    for p in profiles {
        p.intervalLabel.Text := (IntervalUnit.Value == 1) ? "Interval (ms):"
                             : (IntervalUnit.Value == 2) ? "Interval (sec):"
                             : "Interval (min):"
    }
}
UpdateAllAmountUnitLabels(*) {
    for p in profiles {
        if (p.modeDrop.Value == 2) {
            p.AmountUnitLabel.Text := (DurationUnit.Value == 1) ? "Amount (sec):"
                                   : (DurationUnit.Value == 2) ? "Amount (min):"
                                   : "Amount (h):"
        } else {
            p.AmountUnitLabel.Text := "Amount:"
        }
    }
	UpdateAmountVisibility()
}
UpdateAmountVisibility() {
    if (tabCtrl.Value > 3)
        return
	prof := GetActiveProfile()
	isClickOutput := (prof.outputMode.Value == 1)
	isHold := isClickOutput && (prof.modeDrop.Value == 3)
    isNotHold := isClickOutput && (prof.modeDrop.Value != 3)
    prof.AmountUnitLabel.Visible := isNotHold
    prof.amountEdit.Visible := isNotHold
	prof.HoldDelayToggle.Visible := isHold
}
EnableSaveButton(*) {
	PresetSaveBtn.Enabled := true
}
DisableSaveButton(*) {
	PresetSaveBtn.Enabled := false
}
UpdateOutputMode(*) {
	for p in profiles {
		if (p.outputMode.Value == 2) {
			p.IntervalEdit.Visible := false
			p.IntervalLabel.Visible := false
			p.modeDrop.Visible := false
			p.modeDropLabel.Visible := false
			p.AmountUnitLabel.Visible := false
			p.amountEdit.Visible := false
			p.HoldDelayToggle.Visible := false
			
			p.OutputHoldAmountLabel.Visible := true
			p.OutputHoldAmountEdit.Visible := true
			p.OutputHoldAmountUnitLabel.Visible := true 
			p.OutputHoldAmountUnit.Visible := true
		} else {
			p.OutputHoldAmountLabel.Visible := false
			p.OutputHoldAmountEdit.Visible := false
			p.OutputHoldAmountUnitLabel.Visible := false 
			p.OutputHoldAmountUnit.Visible := false
			
			p.IntervalEdit.Visible := true
			p.IntervalLabel.Visible := true
			p.modeDrop.Visible := true
			p.modeDropLabel.Visible := true
			if (p.modeDrop.Value == 3) {
				p.HoldDelayToggle.Visible := true
			} else if (p.modeDrop.Value == 2 || p.modeDrop.Value == 1) {
				p.AmountUnitLabel.Visible := true
				p.amountEdit.Visible := true
			}
		}
	}
}
OnHoldTimeEdited(*) {
    HoldTimeValues[HoldTimeDrop.Value] := HoldTimeEdit.Value
    CheckHoldTimeWarning()
}
UpdateHoldTimeControls(*) {
    m := HoldTimeDrop.Value
    HoldTimeEdit.Value := HoldTimeValues[m]
    HoldTimeEdit.Enabled := !HoldTimeAuto[m]
    HoldTimeModeBtn.Text := HoldTimeAuto[m] ? "Auto" : "Manual"
}
UpdatePressCounter() {
    static shown := -1
    if (Stats.presses != shown) {
        shown := Stats.presses
        PressCounterText.Text := "Presses: " . shown
    }
}
SetTimer(UpdatePressCounter, 100)
SetTimer(SaveCounter, 5000)
OnExit(SaveCounterOnExit)

AutoSave() {
	if (PresetSaveBtn.Enabled)
		OnPresetSave()
}
ToggleHoldTimeAuto(*) {
    m := HoldTimeDrop.Value
    HoldTimeAuto[m] := !HoldTimeAuto[m]
    UpdateHoldTimeControls()
    CheckHoldTimeWarning()
}
RebindHotkey(btnCtrl, actionType) {
    oldText := btnCtrl.Text
    btnCtrl.Text := "[ ... ]"

    EnableRecordingHook((type, key) => SaveNewHotkey(btnCtrl, actionType, oldText, key))
}
AlwaysOnTopToggle(ctrl, *) {
    if (ctrl.Value == 1)
        mainGui.Opt("+AlwaysOnTop")
    else
        mainGui.Opt("-AlwaysOnTop")
}
GetHoldMs(prof) {
    mode := prof.modeDrop.Value
    if (HoldTimeAuto[mode]) {
        unitMult := (IntervalUnit.Value == 2) ? 1000 : (IntervalUnit.Value == 3) ? 60000 : 1
        intervalMs := (IsNumber(prof.intervalEdit.Value) ? Number(prof.intervalEdit.Value) : 0) * unitMult
        return Min(intervalMs * HoldAutoPercent, HoldAutoMaxMs)
    }
    return IsNumber(HoldTimeValues[mode]) ? Number(HoldTimeValues[mode]) : 0
}
; Rebind Buttons
RecordKeyButton := mainGui.AddButton("x80 y137 w55 h27", ShowNameHotkeys["RecordKey"])
RecordKeyButton.OnEvent("Click", (btn, *) => RebindHotkey(btn, "RecordKey"))

PlayKeyButton := mainGui.AddButton("x200 y137 w55 h27", ShowNameHotkeys["PlayKey"])
PlayKeyButton.OnEvent("Click", (btn, *) => RebindHotkey(btn, "PlayKey"))

StopKeyButton := mainGui.AddButton("x140 y137 w55 h27", ShowNameHotkeys["StopKey"])
StopKeyButton.OnEvent("Click", (btn, *) => RebindHotkey(btn, "StopKey"))

ProfileOneKeyButton := mainGui.AddButton("x80 y115 w55 h20", ShowNameHotkeys["TabOneKey"])
ProfileOneKeyButton.OnEvent("Click", (btn, *) => RebindHotkey(btn, "TabOneKey"))

ProfileTwoKeyButton := mainGui.AddButton("x140 y115 w55 h20", ShowNameHotkeys["TabTwoKey"])
ProfileTwoKeyButton.OnEvent("Click", (btn, *) => RebindHotkey(btn, "TabTwoKey"))

ProfileThreeKeyButton := mainGui.AddButton("x200 y115 w55 h20", ShowNameHotkeys["TabThreeKey"])
ProfileThreeKeyButton.OnEvent("Click", (btn, *) => RebindHotkey(btn, "TabThreeKey"))

mainGui.AddText("x25 y380", "Credits: Erimell                                  1.0.0")

ResetRebindButtonTexts() {
    RecordKeyButton.Text := ShowNameHotkeys["RecordKey"]
    PlayKeyButton.Text := ShowNameHotkeys["PlayKey"]
    StopKeyButton.Text := ShowNameHotkeys["StopKey"]
    ProfileOneKeyButton.Text := ShowNameHotkeys["TabOneKey"]
    ProfileTwoKeyButton.Text := ShowNameHotkeys["TabTwoKey"]
    ProfileThreeKeyButton.Text := ShowNameHotkeys["TabThreeKey"]
}

; HoldTime Warning
HoldTimeEdit.OnEvent("Change", CheckHoldTimeWarning.Bind(prof))
prof.intervalEdit.OnEvent("Change", CheckHoldTimeWarning.Bind(prof))

IntervalUnit.OnEvent("Change", CheckHoldTimeWarning.Bind(prof))

CheckHoldTimeWarning(*) {
	if (prof.outputMode.Value != 2) {
		unitMult := (IntervalUnit.Value == 2) ? 1000 : (IntervalUnit.Value == 3) ? 60000 : 1

		for p in profiles {
			mode := p.modeDrop.Value
			holdMs := IsNumber(HoldTimeValues[mode]) ? Number(HoldTimeValues[mode]) : 0
			intervalMs := (IsNumber(p.intervalEdit.Value) ? Number(p.intervalEdit.Value) : 0) * unitMult

			if (!HoldTimeAuto[mode] && holdMs > intervalMs)
				p.LowIntervalWarning.Text := "Warning! Hold time exceeds interval!"
			else
				p.LowIntervalWarning.Text := ""
		}
	}
}

tabCtrl.UseTab()
tabCtrl.Value := 1

for actionType, key in Hotkeys {
    if (key != "") {
        try Hotkey(key, OnHotkeyTrigger.bind(actionType), "On")
    }
}

; Load the last used profile (if any) and fill the profile list
InitPresets()

; Show GUI on monitor with mouse
;==========================================
PresetSaveBtn.Enabled := false
UpdateOutputMode()
UpdateAmountVisibility()
UpdateHoldTimeControls()
tabCtrl.UseTab()
mainGui.OnEvent("Close", (*) => ExitApp())
ShowGuiOnMouseMonitor(mainGui, 280, 420)

ShowGuiOnMouseMonitor(guiObj, width := 280, height := 420) {
    CoordMode "Mouse", "Screen"
    MouseGetPos(&mouseX, &mouseY)

    targetMonitor := 1
    monitorCount := MonitorGetCount()

    loop monitorCount {
        MonitorGetWorkArea(A_Index, &left, &top, &right, &bottom)
        if (mouseX >= left && mouseX <= right && mouseY >= top && mouseY <= bottom) {
            targetMonitor := A_Index
            break
        }
    }

    MonitorGetWorkArea(targetMonitor, &monLeft, &monTop, &monRight, &monBottom)

    posX := monLeft + Round(((monRight - monLeft) - width) / 2)
    posY := monTop  + Round(((monBottom - monTop) - height) / 2)

    guiObj.Show("x" . posX . " y" . posY . " w" . width . " h" . height)
}
ShowHotkeyNotice() {
    keys := ""
    for action in HotkeyActions
        keys .= "    " . ShowNameHotkeys[action] . ":  " . Hotkeys[action] . "`n"

    MsgDialog("VibeClicker uses these hotkeys:`n" . keys
        . "`nThese buttons will not work in any other programs while VibeClicker is runnng."
        . "`n"
        . "You can change them under Settings > Rebind hotkeys.`n`n"
		. "Disable this message in settings.")
}
if (!WarningPopup.Value) {
	ShowHotkeyNotice()
}

OnMessage(0x0201, OnGuiClick)

OnGuiClick(wParam, lParam, msg, hwnd) {
    try {
        clickedClass := WinGetClass(hwnd)

        if (clickedClass != "Edit" && clickedClass != "ListBox" && clickedClass != "ComboBox") {
            ControlFocus(mainGui.Hwnd)
        }
    }
}

; ToolTips
;==========================================
CheckHover() {
    global DisableToolTips
    global AlwaysOnTop
    global HoldTimeEdit
    global ProfileOneKeyButton
    global ProfileTwoKeyButton
    global ProfileThreeKeyButton
    global modeDrop
    global prof
    global profiles
    global TabOneKey
    global TabTwoKey
    global TabThreeKey
    global RecordKeyButton
    global StopKeyButton
    global PlayKeyButton
    global DurationUnit
    static lastCtrl := 0
    winHwnd := 0
    ctrlHwnd := 0

    MouseGetPos(,, &winHwnd, &ctrlHwnd, 2)

    if (ctrlHwnd == lastCtrl)
        return

    lastCtrl := ctrlHwnd

    SetTimer(ToolTip, 0)
    ToolTip()

    if (ctrlHwnd != 0 && DisableToolTips.Value == 0) {
        if (ctrlHwnd == DisableToolTips.Hwnd) {
            ToolTip("Look at me! I'm a ToolTip!`n"
                . "Default: Off")
            SetTimer(ToolTip, -10000)
            return
        }
        if (ctrlHwnd == AlwaysOnTop.Hwnd) {
            ToolTip("Always keep this window on top of others, such as games.")
            SetTimer(ToolTip, -5500)
            return
        }
        if (ctrlHwnd == HoldTimeEdit.Hwnd) {
            ToolTip("Choose how long to keep the recorded button/key held down.`n"
                . "Default: 25`n"
                . "Please note that games need a certain minimum amount of hold time to register keypresses.")
            SetTimer(ToolTip, -10000)
            return
        }
		if (ctrlHwnd == HoldTimeModeBtn.Hwnd) {
			if (HoldTimeAuto[HoldTimeDrop.Value])
				ToolTip("Auto: Hold time is " . Round(HoldAutoPercent * 100) . "% of the interval, at most " . HoldAutoMaxMs . " ms.`nClick to switch to Manual.")
			else
				ToolTip("Manual: You set the hold time yourself.`nClick to switch to Auto.")
		}
        if (ctrlHwnd != 0 && IsSet(profiles)) {
            for prof in profiles {
                if (HasProp(prof, "stopButton") && prof.stopButton && prof.stopButton.Hwnd == ctrlHwnd) {
                    ToolTip("Escape will always stop")
                    return
                }
                if (HasProp(prof, "modeDrop") && prof.modeDrop && prof.modeDrop.Hwnd == ctrlHwnd) {
					currentMode := prof.modeDrop.Value
					holdText := "`nHold time: " . Round(GetHoldMs(prof), 1) . " ms" . (HoldTimeAuto[currentMode] ? " (auto)" : "")

					if (currentMode == 1) {
						ToolTip("Number of presses" . holdText)
					} else if (currentMode == 2) {
						ToolTip(DurationUnit.Text . holdText . "`nDo not use this if you require precision in the number of presses, Loop is better for that")
					} else {
						ToolTip("Clicks repeat while 'Play' is held down" . holdText)
					}
				}
				if (HasProp(prof, "HoldDelayToggle") && prof.HoldDelayToggle && prof.HoldDelayToggle.Hwnd == ctrlHwnd) {
                    ToolTip("Add a small 150ms delay after the first press in Hold mode"
					. "`nThis makes it easier to press just once")
                    return
                }
				if (HasProp(prof, "outputMode") && prof.outputMode && prof.outputMode.Hwnd == ctrlHwnd) {
                    ToolTip("Click: Presses the recorded button`n"
					. "Hold: Holds the recorded button")
                    return
                }
            }
        }
		; Rebind Hotkeys
        if (IsSet(ProfileOneKeyButton) && ctrlHwnd == ProfileOneKeyButton.Hwnd) {
            ToolTip("Hotkey: " . Hotkeys["TabOneKey"])
        }
        if (IsSet(ProfileTwoKeyButton) && ctrlHwnd == ProfileTwoKeyButton.Hwnd) {
            ToolTip("Hotkey: " . Hotkeys["TabTwoKey"])
        }
        if (IsSet(ProfileThreeKeyButton) && ctrlHwnd == ProfileThreeKeyButton.Hwnd) {
            ToolTip("Hotkey: " . Hotkeys["TabThreeKey"])
        }
        if (IsSet(RecordKeyButton) && ctrlHwnd == RecordKeyButton.Hwnd) {
            ToolTip("Hotkey: " . Hotkeys["RecordKey"])
        }
        if (IsSet(StopKeyButton) && ctrlHwnd == StopKeyButton.Hwnd) {
            ToolTip("Hotkey: " . Hotkeys["StopKey"])
        }
        if (IsSet(PlayKeyButton) && ctrlHwnd == PlayKeyButton.Hwnd) {
            ToolTip("Hotkey: " . Hotkeys["PlayKey"])
        }

        ; Profile bar
        if (ctrlHwnd == PresetDrop.Hwnd) {
            ToolTip("Select a saved profile to load")
        }
        if (ctrlHwnd == PresetSaveBtn.Hwnd && PresetSaveBtn.Enabled == true) {
            ToolTip("Save the current settings to the selected profile")
        } else if (ctrlHwnd == PresetSaveBtn.Hwnd && PresetSaveBtn.Enabled == false) {
			ToolTip("Nothing new to save")
		}
        if (ctrlHwnd == PresetNewBtn.Hwnd) {
            ToolTip("Create a new profile from the current settings")
        }
        if (ctrlHwnd == PresetDeleteBtn.Hwnd) {
            ToolTip("Delete the selected profile")
        }
    }
}

tabCtrl.OnEvent("Change", OnTabChange)

; Started last so every control exists before the first tick
SetTimer(CheckHover, 100)

OnTabChange(ctrl, *) {
    currentTab := ctrl.Value
	UpdateAmountVisibility()
}

GetActiveProfile() {
    global tabCtrl, profiles

    if (!IsSet(tabCtrl) || !IsSet(profiles))
        return ""

    currentTab := tabCtrl.Value

    if (currentTab >= 1 && currentTab <= profiles.Length) {
        return profiles[currentTab]
    }
    return profiles[1]
}

; Profiles (saved settings)
; ==========================================
; Stored in VibeClicker_Profiles.ini next to the script.
; Saved per profile: for each tab the recorded input, interval, playback mode and amount;
; plus hold times, both checkboxes, both unit dropdowns and all hotkeys.

InitPresets() {
    global CurrentPreset
    RefreshPresetList()

    if (!FileExist(PresetFile))
        return

	v := IniRead(PresetFile, PresetMetaSection, "TotalPresses", 0)
    Stats.presses := Stats.saved := IsInteger(v) ? Integer(v) : 0

    last := ""
    try last := IniRead(PresetFile, PresetMetaSection, "LastProfile", "")
	try WarningPopup.Value := PresetReadInt(PresetMetaSection, "DisableStartupNotice", 0, 0, 1)

    if (last != "" && LoadPresetData(last)) {
        CurrentPreset := last
        RefreshPresetList(last)
    }
}

EnsurePresetFile() {
    ; Created as UTF-16 so profile names with any characters work
    if (!FileExist(PresetFile))
        FileAppend("; VibeClicker profiles - one [section] per profile`n", PresetFile, "UTF-16")
}

GetPresetNames() {
    names := []
    if (!FileExist(PresetFile))
        return names

    sections := ""
    try {
        sections := IniRead(PresetFile)
    } catch {
        return names
    }

    for n in StrSplit(sections, "`n", "`r") {
        if (n != "" && n != PresetMetaSection)
            names.Push(n)
    }
    return names
}

PresetExists(name) {
    for n in GetPresetNames() {
        if (n = name)
            return true
    }
    return false
}

RefreshPresetList(selectName := "") {
    names := GetPresetNames()
    PresetDrop.Delete()
    if (names.Length)
        PresetDrop.Add(names)

    if (selectName != "") {
        for i, n in names {
            if (n = selectName) {
                PresetDrop.Choose(i)
                break
            }
        }
    }
}

ValidatePresetName(name) {
    if (name == "")
        return "Please enter a name"
    if (InStr(name, "[") || InStr(name, "]"))
        return "The name cannot contain [ or ]."
    if (name = PresetMetaSection)
        return "That name is reserved"
    if (StrLen(name) > 40)
        return "Please use at most 40 characters"
    return ""
}

SaveLastPreset(name) {
    try {
        EnsurePresetFile()
        IniWrite(name, PresetFile, PresetMetaSection, "LastProfile")
    }
}
OnStartupNoticeToggle(ctrl, *) {
    try {
        EnsurePresetFile()
        IniWrite(ctrl.Value, PresetFile, PresetMetaSection, "DisableStartupNotice")
    }
}
SaveCounter(*) {
    if (Stats.presses == Stats.saved)
        return                          ; nothing new, no disk access

    for p in profiles {
        if p.playing
            return                      ; never write to disk in the middle of a playback
    }

    try {
        EnsurePresetFile()
        IniWrite(Stats.presses, PresetFile, PresetMetaSection, "TotalPresses")
        Stats.saved := Stats.presses
    }
}

SaveCounterOnExit(*) {
    SaveCounter()
    return 0                            ; 0 = let the script exit normally
}

PresetReadInt(section, key, defVal, minV, maxV) {
    v := IniRead(PresetFile, section, key, defVal)
    if (!IsInteger(v))
        return defVal
    v := Integer(v)
    return (v < minV || v > maxV) ? defVal : v
}

PresetReadNumber(section, key, defVal) {
    v := IniRead(PresetFile, section, key, defVal)
    return IsInteger(v) ? v : defVal
}

SavePresetData(name) {
    global profiles, Hotkeys, HotkeyActions

    try {
        EnsurePresetFile()
        IniDelete(PresetFile, name)

        for p in profiles {
            pre := "Tab" . p.index
            IniWrite(p.recordedType,         		PresetFile, name, pre . "Type")
            IniWrite(p.recordedKey,          		PresetFile, name, pre . "Key")
			IniWrite(p.outputMode.Value,       		PresetFile, name, pre . "OutputMode")
            IniWrite(p.intervalEdit.Value,   		PresetFile, name, pre . "Interval")
            IniWrite(p.modeDrop.Value,       		PresetFile, name, pre . "Mode")
            IniWrite(p.amountEdit.Value,     		PresetFile, name, pre . "Amount")
			IniWrite(p.HoldDelayToggle.Value, 		PresetFile, name, pre . "HoldDelay")
			IniWrite(p.OutputHoldAmountEdit.Value,	PresetFile, name, pre . "OutputHoldAmount")
			IniWrite(p.OutputHoldAmountUnit.Value,	PresetFile, name, pre . "OutputHoldUnit")
        }

        IniWrite(HoldTimeValues[1], 				PresetFile, name, "HoldTimeLoop")
		IniWrite(HoldTimeValues[2], 				PresetFile, name, "HoldTimeDuration")
		IniWrite(HoldTimeValues[3], 				PresetFile, name, "HoldTimeHold")
        IniWrite(DisableToolTips.Value,   			PresetFile, name, "DisableToolTips")
        IniWrite(AlwaysOnTop.Value,               	PresetFile, name, "AlwaysOnTop")
        IniWrite(DurationUnit.Value,              	PresetFile, name, "DurationUnit")
        IniWrite(IntervalUnit.Value,              	PresetFile, name, "IntervalUnit")

		for i, auto in HoldTimeAuto
			IniWrite(auto ? 1 : 0, PresetFile, name, "HoldAuto" . i)
        
		for action in HotkeyActions
            IniWrite(Hotkeys[action], PresetFile, name, "Hotkey_" . action)

        return true
    } catch as err {
        MsgDialog("Could not save the profile to:`n" . PresetFile . "`n`n" . err.Message, "Iconx")
        return false
    }
}

LoadPresetData(name) {
    global profiles, Hotkeys, HotkeyActions

    if (!PresetExists(name))
        return false

    StopAll()
    ResetRebindButtonTexts()

    try {
        for p in profiles {
            pre := "Tab" . p.index

            rType := IniRead(PresetFile, name, pre . "Type", "")
            rKey  := IniRead(PresetFile, name, pre . "Key", "")
            if ((rType != "Keyboard" && rType != "Mouse") || rKey == "") {
                rType := ""
                rKey := ""
            }

            p.recordedType := rType
            p.recordedKey := rKey
            p.recordedText.Text := (rKey != "") ? "Recorded: " . rType . " - " . rKey : "Recorded: Nothing"

			p.outputMode.Value			:= PresetReadInt(name, pre . "OutputMode", 1, 1, 2)
            p.intervalEdit.Value 		:= PresetReadNumber(name, pre . "Interval", "30")
            p.modeDrop.Value     		:= PresetReadInt(name, pre . "Mode", 1, 1, 3)
            p.amountEdit.Value   		:= PresetReadNumber(name, pre . "Amount", "10")
			p.HoldDelayToggle.Value    	:= PresetReadInt(name, pre . "HoldDelay", 0, 0, 1)
			p.OutputHoldAmountEdit.Value	:= PresetReadNumber(name, pre . "OutputHoldAmount", "500")
			p.OutputHoldAmountUnit.Value	:= PresetReadInt(name, pre . "OutputHoldUnit", 1, 1, 3)
		}
		for i in [1, 2, 3]
			HoldTimeAuto[i] := (PresetReadInt(name, "HoldAuto" . i, 1, 0, 1) == 1)
		
        HoldTimeValues[1] 				:= PresetReadNumber(name, "HoldTimeLoop", "25")
		HoldTimeValues[2] 				:= PresetReadNumber(name, "HoldTimeDuration", "25")
		HoldTimeValues[3] 				:= PresetReadNumber(name, "HoldTimeHold", "25")
        DisableToolTips.Value   		:= PresetReadInt(name, "DisableToolTips", 0, 0, 1)
        AlwaysOnTop.Value               := PresetReadInt(name, "AlwaysOnTop", 0, 0, 1)
        AlwaysOnTopToggle(AlwaysOnTop)
        DurationUnit.Value              := PresetReadInt(name, "DurationUnit", 1, 1, 3)
        IntervalUnit.Value              := PresetReadInt(name, "IntervalUnit", 1, 1, 3)

		Loop 3
			HoldTimeAuto[A_Index] := (PresetReadInt(name, "HoldAuto" . A_Index, 0, 0, 1) == 1)
		UpdateHoldTimeControls()

        newKeys := Map()
        for action in HotkeyActions {
            k := IniRead(PresetFile, name, "Hotkey_" . action, "")
            newKeys[action] := (k == "") ? Hotkeys[action] : k
        }
        ApplyAllHotkeys(newKeys)

        UpdateAllHotkeyDisplays()
        UpdateAllIntervalLabels()
        UpdateAllAmountUnitLabels()
        CheckHoldTimeWarning()
		UpdateOutputMode()
        return true
    } catch {
        return false
    }
}

; Turns all old hotkeys off first, then binds the new ones
; (so swapping two keys between actions works correctly)
ApplyAllHotkeys(newKeys) {
    global Hotkeys, HotkeyActions

    for action in HotkeyActions {
        if (Hotkeys[action] != "")
            try Hotkey(Hotkeys[action], "Off")
    }
    for action in HotkeyActions {
        Hotkeys[action] := newKeys[action]
        if (newKeys[action] != "")
            try Hotkey(newKeys[action], OnHotkeyTrigger.Bind(action), "On")
    }
}

; Assign MsgDialog for the all the different popups + make the owner mainGui to not interfere with AlwaysOnTop
MsgDialog(text, options := "", title := "VibeClicker") {
    result := MsgBox(text, title, options . " Owner" . mainGui.Hwnd)
    return result
}

InputDialog(prompt, title := "VibeClicker V0.7", defText := "") {
    result := {Result: "Cancel", Value: ""}

    dlg := Gui("+Owner" . mainGui.Hwnd, title)
    dlg.SetFont("s10", "Segoe UI")
    dlg.AddText("w260", prompt)
    edt := dlg.AddEdit("w260", defText)
    dlg.AddButton("w80 Default", "OK").OnEvent("Click", (*) => (result.Result := "OK", result.Value := edt.Value, dlg.Destroy()))
    dlg.AddButton("x+10 w80", "Cancel").OnEvent("Click", (*) => dlg.Destroy())
    dlg.OnEvent("Close", (*) => dlg.Destroy())
    dlg.OnEvent("Escape", (*) => dlg.Destroy())

    ; Center it over the VibeClicker window (so: same monitor)
    dlg.Show("Hide")
    dlg.GetPos(,, &w, &h)
    mainGui.GetPos(&gx, &gy, &gw, &gh)
    hwnd := dlg.Hwnd

    mainGui.Opt("+Disabled")
    dlg.Show("x" . (gx + (gw - w) // 2) . " y" . (gy + (gh - h) // 2))
    WinWaitClose(hwnd)
    mainGui.Opt("-Disabled")
    WinActivate("ahk_id " . mainGui.Hwnd)

    return result
}

PresetTip(text) {
    ToolTip(text)
    SetTimer(() => ToolTip(), -2000)
}

OnPresetSelected(ctrl, *) {
    global CurrentPreset
    name := ctrl.Text
    if (name == "")
        return

    if (!LoadPresetData(name)) {
        MsgDialog("Could not load the profile '" . name . "'.", "Iconx")
        CurrentPreset := ""
        RefreshPresetList()
        return
    }

    CurrentPreset := name
    SaveLastPreset(name)
    PresetTip("Profile loaded: " . name)
}

OnPresetSave(*) {
    global CurrentPreset
    if (CurrentPreset == "") {
        return
    }

    if (SavePresetData(CurrentPreset)) {
        SaveLastPreset(CurrentPreset)
        PresetTip("Profile saved: " . CurrentPreset)
		DisableSaveButton()
    }
}

OnPresetNew(*) {
    global CurrentPreset
    ib := InputDialog("Name for the new profile (your current settings will be saved in it):", "New profile")
	if (ib.Result != "OK")
        return

    name := Trim(ib.Value)
    problem := ValidatePresetName(name)
    if (problem != "") {
        MsgDialog(problem, "Icon!")
        return
    }

    if (PresetExists(name)) {
        if (MsgDialog("A profile named '" . name . "' already exists. Overwrite it?", "YesNo Icon?") != "Yes")
            return
    }

    if (!SavePresetData(name))
        return

    CurrentPreset := name
    SaveLastPreset(name)
    RefreshPresetList(name)
    PresetTip("Profile created: " . name)
}

OnPresetDelete(*) {
    global CurrentPreset

    if (CurrentPreset == "") {
        MsgDialog("Select a profile to delete first.", "Iconi")
        return
    }

    name := CurrentPreset
    if (MsgDialog("Delete the profile '" . name . "'?", "YesNo Icon?") != "Yes")
        return

    try {
        IniDelete(PresetFile, name)
    } catch as err {
        MsgDialog("Could not delete the profile:`n" . err.Message, "Iconx")
        return
    }

    last := ""
    try last := IniRead(PresetFile, PresetMetaSection, "LastProfile", "")
    if (last = name)
        SaveLastPreset("")

    CurrentPreset := ""
    RefreshPresetList()
    PresetTip("Profile deleted: " . name)
}

; Precise Sleep Until Target QPC Counter
; ==========================================

QPCSleepUntil(targetCount) {
    currentCount := 0
    while true {
        DllCall("QueryPerformanceCounter", "Int64*", &currentCount)
        if (currentCount >= targetCount)
            break
    }
}
IsKeyHeld(key) {
    try {
        return GetKeyState(key, "P")
    }
    return false
}

; Like QPCSleepUntil, but gives up as soon as the key is released or playback is stopped
HoldWaitUntil(prof, targetCount, holdKey) {
    current := 0
    while true {
        if (!prof.playing || !IsKeyHeld(holdKey))
            return false

        DllCall("QueryPerformanceCounter", "Int64*", &current)
        remaining := targetCount - current
        if (remaining <= 0)
            return true

        if (remaining > frequency * 0.02)   ; long wait: don't burn CPU
            Sleep(10)
    }
}

; Recording Hooks
; ==========================================
StartRecording(prof := "") {
    if (prof == "")
        prof := GetActiveProfile()

    if prof.playing
        return

    for p in profiles {
        if p.recording
            StopAll(p)
    }

    prof.recording := true
    prof.recordedType := ""
    prof.recordedKey := ""

    prof.statusText.Text := "Press a key or mouse button..."
    prof.recordedText.Text := "Recorded: Nothing"
    prof.recordButton.Text := "Recording..."

    EnableRecordingHook((type, key) => SaveRecording(prof, type, key))
}

EnableRecordingHook(onCaptureCallback) {
    global activeInputHook, activeRecordingProfile, activeCaptureCallback

    activeCaptureCallback := onCaptureCallback

    activeInputHook := InputHook("V L1")
    activeInputHook.KeyOpt("{All}", "E")
    activeInputHook.OnEnd := (ih) => OnKeyRecorded(ih)
    activeInputHook.Start()

    try Hotkey("~*LButton", (*) => OnMouseRecorded("LButton"), "On")
    try Hotkey("~*RButton", (*) => OnMouseRecorded("RButton"), "On")
    try Hotkey("~*MButton", (*) => OnMouseRecorded("MButton"), "On")
    try Hotkey("~*XButton1", OnMouseRecorded.Bind("XButton1"), "On")
    try Hotkey("~*XButton2", OnMouseRecorded.Bind("XButton2"), "On")

}

DisableRecordingHook() {
    global activeInputHook, activeCaptureCallback

    if (activeInputHook != "") {
        activeInputHook.Stop()
        activeInputHook := ""
    }

    activeCaptureCallback := ""

    try Hotkey("~*LButton", "Off")
    try Hotkey("~*RButton", "Off")
    try Hotkey("~*MButton", "Off")
	try Hotkey("~*XButton1", "Off")
	try Hotkey("~*XButton2", "Off")
}

; Cancels a running recording / hotkey rebinding (used when the profile bar is clicked)
CancelCapture() {
    for p in profiles {
        if p.recording
            StopAll(p)
    }
    DisableRecordingHook()
    CleanUpMouseHooks()
    ResetRebindButtonTexts()
}

OnKeyRecorded(ih) {
    global activeCaptureCallback
    if (!IsSet(activeCaptureCallback) || activeCaptureCallback == "")
        return

    keyName := ih.EndKey != "" ? ih.EndKey : ih.Input
    if (keyName == "")
		return

    cb := activeCaptureCallback
    DisableRecordingHook()
    cb("Keyboard", keyName)
}

OnMouseRecorded(buttonName, *) {
    global activeCaptureCallback
    MouseGetPos(,, &winHwnd, &clickedCtrlHwnd, 2)

    ; Clicking the profile bar cancels the capture instead of being recorded
    if (clickedCtrlHwnd != 0) {
        for c in [PresetDrop, PresetSaveBtn, PresetNewBtn, PresetDeleteBtn] {
            if (c.Hwnd == clickedCtrlHwnd) {
                CancelCapture()
                return
            }
        }
    }

    ; Do not save mouse-inputs when the user clicks "Stop" or "Record"
    if (clickedCtrlHwnd != 0 && IsSet(profiles)) {
        for prof in profiles {
            isStopBtn   := HasProp(prof, "stopButton")   && prof.stopButton   && prof.stopButton.Hwnd == clickedCtrlHwnd
            isRecordBtn := HasProp(prof, "recordButton") && prof.recordButton && prof.recordButton.Hwnd == clickedCtrlHwnd

            if (isStopBtn || isRecordBtn) {
                CleanUpMouseHooks()
                if (IsSet(activeInputHook) && activeInputHook)
                    try activeInputHook.Stop()

                activeCaptureCallback := ""
                return
            }
        }
    }

    if (!IsSet(activeCaptureCallback) || activeCaptureCallback == "")
        return

    cb := activeCaptureCallback
    DisableRecordingHook()
    cb("Mouse", buttonName)
}

SaveRecording(prof, type, key) {
	prof.recording := false
    
	; Backspace and Escape clears the recording
    if (key == "Backspace" || key == "Escape") {
        prof.recordedType := ""
        prof.recordedKey := ""
        prof.recordedText.Text := "Recorded: Nothing"
		prof.statusText.Text := "Status: Ready"
		prof.recordButton.Text := "Record (" . Hotkeys["RecordKey"] . ")"
        return
    }

	prof.recordedType := type
    prof.recordedKey := key

    prof.statusText.Text := "Status: Ready"
    prof.recordedText.Text := "Recorded: " type " - " key
    prof.recordButton.Text := "Record (" . Hotkeys["RecordKey"] . ")"
	PresetSaveBtn.Enabled := true
}

SaveNewHotkey(btnCtrl, actionType, oldText, capturedKey) {
    global Hotkeys
    if (capturedKey == "Escape" || capturedKey == "LButton" || capturedKey == "RButton") {
        btnCtrl.Text := oldText
        return
    } else if (capturedKey == "Backspace") {
		capturedKey := ""
	}

    if (Hotkeys.Has(actionType) && Hotkeys[actionType] != "")
        Hotkey(Hotkeys[actionType], "Off")

    ; Store and bind new key
    Hotkeys[actionType] := capturedKey
    btnCtrl.Text := oldText
    try Hotkey(capturedKey, OnHotkeyTrigger.Bind(actionType), "On")

    ToolTip(capturedKey)
    SetTimer(() => ToolTip(), -2000)
    UpdateAllHotkeyDisplays()
	PresetSaveBtn.Enabled := true
}

OnHotkeyTrigger(actionType, *) {
    if (actionType == "TabOneKey") {
        SelectProfile(1)
        return
    }
    else if (actionType == "TabTwoKey") {
        SelectProfile(2)
        return
    }
    else if (actionType == "TabThreeKey") {
        SelectProfile(3)
        return
    }
	
; Handle Play / Record / Stop
	if (tabCtrl.Value > 3) {
		return
   }

	prof := GetActiveProfile()

	if (actionType == "PlayKey") {
		if (prof)
			StartPlayback(prof)
	}
	else if (actionType == "RecordKey") {
		if (prof)
           StartRecording(prof)
	}
	else if (actionType == "StopKey") {
		for p in profiles {
			if (p.playing || p.recording)
				StopAll(p)
		}
	}
}

SelectProfile(tabIndex) {
    global tabCtrl
    if IsSet(tabCtrl)
        tabCtrl.Value := tabIndex
	UpdateAmountVisibility()
}

; Start Playback
; ==========================================
StartPlayback(prof := "", viaHotkey := false) {
    if (prof == "")
        prof := GetActiveProfile()

    if prof.recording || prof.playing
        return
	
	isHold := (prof.modeDrop.Value == 3)

    if (prof.recordedKey == "") {
        MsgBox("Nothing has been recorded on Tab " prof.index ".", "VibeClicker")
        return
    }

	; OUTPUT MODE: HOLD (hold the recorded input down for Amount x Unit)
	if (prof.outputMode.Value == 2) {
		holdAmountVal := Trim(prof.OutputHoldAmountEdit.Value)
		if (holdAmountVal == "" || !IsNumber(holdAmountVal) || Number(holdAmountVal) <= 0) {
			MsgBox("Please enter a valid amount-value.", "VibeClicker")
			prof.OutputHoldAmountEdit.Focus()
			return
		}

		holdUnit := Integer(prof.OutputHoldAmountUnit.Value)
		if (holdUnit == 1) {
			holdDurationMs := Number(holdAmountVal)
		} else if (holdUnit == 2) {
			holdDurationMs := Number(holdAmountVal) * 1000
		} else {
			holdDurationMs := Number(holdAmountVal) * 60000
		}

		DllCall("Winmm.dll\timeBeginPeriod", "UInt", 1)

		prof.playing := true
		prof.statusText.Text := "Status: Holding"

		startCount := 0
		DllCall("QueryPerformanceCounter", "Int64*", &startCount)
		HoldRecordedInput(prof, startCount + Integer((holdDurationMs / 1000.0) * frequency))

		prof.playing := false
		prof.statusText.Text := "Status: Ready"

		DllCall("Winmm.dll\timeEndPeriod", "UInt", 1)
		return
	}

    intervalVal := Trim(prof.intervalEdit.Value)
    if (intervalVal == "" || !IsNumber(intervalVal) || Number(intervalVal) <= 0) {
        MsgBox("Please enter a valid interval-value.", "VibeClicker")
        prof.intervalEdit.Focus()
        return
    }
	if (!isHold) {
		AmountVal := Trim(prof.amountEdit.Value)
		if (AmountVal == "" || !IsNumber(AmountVal) || Number(AmountVal) <= 0) {
			MsgBox("Please enter a valid amount-value.", "VibeClicker")
			prof.amountEdit.Focus()
			return
		}
    }

    Intunit := Integer(Intervalunit.Value)

    if (Intunit == 1) {
        interval := Number(prof.intervalEdit.Value)
    } else if (Intunit == 2) {
        interval := Number(prof.intervalEdit.Value * 1000)
    } else if (Intunit == 3) {
        interval := Number(prof.intervalEdit.Value * 60000)
    }

    amount := isHold ? 1 : Number(prof.amountEdit.Value)

	holdMs := GetHoldMs(prof)
    holdTicks := Integer((holdMs / 1000.0) * frequency)

    if (interval < 0) {
        MsgBox("Interval cannot be negative.", "VibeClicker")
        return
    }

    if (amount <= 0) {
        MsgBox("Amount must be greater than 0.", "VibeClicker")
        return
    }

    DllCall("Winmm.dll\timeBeginPeriod", "UInt", 1)

    prof.playing := true
    prof.statusText.Text := "Status: Playing"

    intervalTicks := Integer((interval / 1000.0) * frequency)

    startCount := 0
    DllCall("QueryPerformanceCounter", "Int64*", &startCount)

    ; LOOP MODE
    if (prof.modeDrop.Value == 1) {
        loops := Integer(amount)
        nextTargetTicks := startCount

        Loop loops {
            if !prof.playing
                break

            PerformRecordedInput(prof, holdTicks)

            if !prof.playing
                break

            if (intervalTicks > 0) {
                nextTargetTicks += intervalTicks
                QPCSleepUntil(nextTargetTicks)
            }
        }
    }
    ; DURATION MODE
    else if (prof.modeDrop.Value == 2) {

        Dunit := Integer(DurationUnit.Value)

        if (Dunit == 1) {
            durationTicks := Integer(((amount * 1.0) * frequency) -1 )
        } else if (Dunit == 2) {
            durationTicks := Integer(((amount * 60.0) * frequency) -1 )
        } else if (Dunit == 3) {
            durationTicks := Integer(((amount * 3600.0) * frequency) -1 )
        }

        endCount := startCount + durationTicks
        nextTargetTicks := startCount

        global DisableToolTips

		while prof.playing {
			PerformRecordedInput(prof, holdTicks)

			if !prof.playing
				break

			if (intervalTicks > 0) {
				current := 0
				DllCall("QueryPerformanceCounter", "Int64*", &current)
				nextTargetTicks := current + intervalTicks
			}

			; Stop immediately if the next target tick exceeds duration
			if (nextTargetTicks > endCount)
				break

			QPCSleepUntil(nextTargetTicks)
		}
	}
	; HOLD MODE
    else {
        holdKey := Hotkeys["PlayKey"]
		
		delayTicks := 0
		if (prof.HoldDelayToggle.Value == 1) {
			delayTicks := Integer((HoldStartDelayMs / 1000.0) * frequency)
		}
		
		nextTargetTicks := startCount + Max(intervalTicks, delayTicks)

        while (prof.playing && IsKeyHeld(holdKey)) {
            PerformRecordedInput(prof, holdTicks)

            if (!prof.playing || !IsKeyHeld(holdKey))
                break

            if (intervalTicks > 0) {
                nextTargetTicks += intervalTicks
                if (!HoldWaitUntil(prof, nextTargetTicks, holdKey))
                    break
            }
        }
	}

    prof.playing := false
    prof.statusText.Text := "Status: Ready"

    DllCall("Winmm.dll\timeEndPeriod", "UInt", 1)
}

PerformRecordedInput(prof, holdTicks) {
	Stats.presses++
    startCount := 0
    if (prof.recordedType == "Keyboard") {
        SendEvent("{" prof.recordedKey " down}")
        DllCall("QueryPerformanceCounter", "Int64*", &startCount)
        QPCSleepUntil(startCount + holdTicks)
        SendEvent("{" prof.recordedKey " up}")
    }
    else if (prof.recordedType == "Mouse") {
        Click(prof.recordedKey " down")
        DllCall("QueryPerformanceCounter", "Int64*", &startCount)
        QPCSleepUntil(startCount + holdTicks)
        Click(prof.recordedKey " up")
    }
}
HoldRecordedInput(prof, endCount) {
    Stats.presses++
    current := 0

    if (prof.recordedType == "Keyboard")
        SendEvent("{" prof.recordedKey " down}")
    else if (prof.recordedType == "Mouse")
        Click(prof.recordedKey " down")

    try {
        while (prof.playing) {
            DllCall("QueryPerformanceCounter", "Int64*", &current)
            remaining := endCount - current
            if (remaining <= 0)
                break
            if (remaining > frequency * 0.02)   ; long wait: sleep, lets the Stop hotkey interrupt
                Sleep(10)
            ; last ~20 ms: spin for millisecond precision
        }
    } finally {
        if (prof.recordedType == "Keyboard")
            SendEvent("{" prof.recordedKey " up}")
        else if (prof.recordedType == "Mouse")
            Click(prof.recordedKey " up")
    }
}
StopAll(prof := "") {
    if (prof == "") {
        for p in profiles {
            p.recording := false
            p.playing := false
            p.recordButton.Text := "Record (" . Hotkeys["RecordKey"] . ")"
            p.statusText.Text := "Status: Ready"
        }
        DisableRecordingHook()
    } else {
        prof.recording := false
        prof.playing := false
        prof.recordButton.Text := "Record (" . Hotkeys["RecordKey"] . ")"
        prof.statusText.Text := "Status: Ready"
        DisableRecordingHook()
    }
    DllCall("Winmm.dll\timeEndPeriod", "UInt", 1)
}