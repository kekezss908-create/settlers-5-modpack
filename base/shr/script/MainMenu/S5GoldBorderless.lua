-- Use the same saved preference in the main and in-game graphics projects.
S5GoldBorderlessUI = S5GoldBorderlessUI or {}

function S5GoldBorderlessUI.Refresh()
    local saved
    if type(S5GoldBorderlessGet)=="function" and type(S5GoldBorderlessSet)=="function" then
        saved=S5GoldBorderlessGet()
    end
    local available=saved==0 or saved==1
    local disabled=available and 0 or 1
    XGUIEng.DisableButton("S5GoldBorderlessOff",disabled)
    XGUIEng.DisableButton("S5GoldBorderlessOn",disabled)
    XGUIEng.HighLightButton("S5GoldBorderlessOff",saved==0 and 1 or 0)
    XGUIEng.HighLightButton("S5GoldBorderlessOn",saved==1 and 1 or 0)
    local status="После перезапуска"
    if not available then
        status="Недоступно"
    elseif S5GoldBorderlessUI.Failed then
        status="Ошибка сохранения"
    end
    XGUIEng.SetText("S5GoldBorderlessStatus",status)
    return saved
end

function S5GoldBorderlessUI.Set(value)
    if value~=0 and value~=1 then return false end
    if type(S5GoldBorderlessSet)~="function" then return false end
    local saved=S5GoldBorderlessSet(value)
    S5GoldBorderlessUI.Failed=saved~=true
    S5GoldBorderlessUI.Refresh()
    return saved==true
end
