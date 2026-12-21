#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <cstrike>

#define PLUGIN_VERSION "1.4.0"

public Plugin myinfo =
{
    name = "Local BOT Head Assist",
    author = "Codex",
    description = "One arcade headshot per shot for bots and players",
    version = PLUGIN_VERSION,
    url = "https://github.com/zhongyun1213-design/css-local-bot-head-assist"
};

float startDir[MAXPLAYERS+1][3], nextHit[MAXPLAYERS+1];
int syntheticVictim, syntheticAttacker;
bool held[MAXPLAYERS+1];
int selected[MAXPLAYERS+1], shotTick[MAXPLAYERS+1];

public void OnPluginStart()
{
    RegConsoleCmd("+sm_bot_head", Down);
    RegConsoleCmd("-sm_bot_head", Up);
    HookEvent("round_start", Reset);
    HookEvent("player_death", Death, EventHookMode_Pre);
    HookEvent("weapon_fire", Fired);
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i))
        {
            SDKHook(i, SDKHook_OnTakeDamage, Damage);
        }
    }
}

public void OnClientPutInServer(int c)
{
    SDKHook(c, SDKHook_OnTakeDamage, Damage);
}

public Action Damage(int victim, int &attacker, int &inflictor, float &damage, int &type)
{
    // While the key is held and a target is selected, suppress the normal bullet
    // damage: the shot is resolved by Fired() as one arcade headshot.
    if (!syntheticVictim && attacker > 0 && attacker <= MaxClients && held[attacker]
        && (type & DMG_BULLET) != 0
        && (selected[attacker] != 0 || shotTick[attacker] == GetGameTickCount()))
    {
        return Plugin_Handled;
    }
    return Plugin_Continue;
}

public void Fired(Event event, const char[] name, bool dontBroadcast)
{
    int c = GetClientOfUserId(event.GetInt("userid"));
    if (c <= 0 || !held[c] || !IsPlayerAlive(c))
    {
        return;
    }
    int target = GetClientOfUserId(selected[c]);
    selected[c] = 0;
    if (target > 0)
    {
        shotTick[c] = GetGameTickCount();
    }
    // Targets may be BOTs or real players; only living enemies on a real team count.
    if (target <= 0 || !IsClientInGame(target) || !IsPlayerAlive(target) || GetClientTeam(target) == GetClientTeam(c))
    {
        return;
    }
    int gun = GetEntPropEnt(c, Prop_Send, "m_hActiveWeapon");
    if (gun <= MaxClients || !IsValidEntity(gun))
    {
        return;
    }
    float eye[3], point[3];
    GetClientEyePosition(c, eye);
    GetClientEyePosition(target, point);
    point[2] -= 2.0;
    Handle tr = TR_TraceRayFilterEx(eye, point, MASK_SHOT, RayType_EndPoint, Filter, c);
    bool visible = TR_GetEntityIndex(tr) == target || TR_GetFraction(tr) > 0.99;
    delete tr;
    if (!visible)
    {
        return;
    }
    char cls[64];
    GetEdictClassname(gun, cls, sizeof(cls));
    syntheticVictim = target;
    syntheticAttacker = c;
    SDKHooks_TakeDamage(target, gun, c, 10000.0, DMG_BULLET | CS_DMG_HEADSHOT, gun, NULL_VECTOR, point);
    syntheticVictim = 0;
    syntheticAttacker = 0;
    LogMessage("HEADSHOT attacker=%N(%d) victim=%N(%d) bot=%d gun=%s", c, c, target, target, IsFakeClient(target) ? 1 : 0, cls);
}

public void Death(Event e, const char[] n, bool b)
{
    if (syntheticVictim && GetClientOfUserId(e.GetInt("userid")) == syntheticVictim && GetClientOfUserId(e.GetInt("attacker")) == syntheticAttacker)
    {
        e.SetBool("headshot", true);
    }
}

public void OnClientDisconnect(int client)
{
    held[client] = false;
}

public void Reset(Event e, const char[] n, bool b)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        held[i] = false;
    }
}

public Action Down(int c, int a)
{
    if (c > 0 && !IsFakeClient(c))
    {
        held[c] = true;
        float ang[3];
        GetClientEyeAngles(c, ang);
        GetAngleVectors(ang, startDir[c], NULL_VECTOR, NULL_VECTOR);
        nextHit[c] = 0.0;
        LogMessage("CHAIN press client=%d", c);
    }
    return Plugin_Handled;
}

public Action Up(int c, int a)
{
    if (c > 0)
    {
        held[c] = false;
        selected[c] = 0;
    }
    return Plugin_Handled;
}

public bool Filter(int entity, int mask, any client)
{
    return entity != client;
}

public Action OnPlayerRunCmd(int c, int &buttons, int &impulse, float vel[3], float angles[3], int &weapon)
{
    if (!held[c] || IsFakeClient(c) || !IsPlayerAlive(c) || GetClientTeam(c) < 2)
    {
        return Plugin_Continue;
    }
    if (GetGameTime() < nextHit[c])
    {
        return Plugin_Continue;
    }
    int gun = GetEntPropEnt(c, Prop_Send, "m_hActiveWeapon");
    if (gun <= MaxClients || !IsValidEntity(gun) || !HasEntProp(gun, Prop_Send, "m_iClip1"))
    {
        return Plugin_Continue;
    }
    char classname[64];
    GetEntityClassname(gun, classname, sizeof(classname));
    if (StrContains(classname, "grenade") != -1 || StrEqual(classname, "weapon_flashbang") || StrEqual(classname, "weapon_smokegrenade") || StrEqual(classname, "weapon_c4") || StrEqual(classname, "weapon_knife"))
    {
        return Plugin_Continue;
    }
    float eye[3], viewDir[3], point[3], dir[3], bestPoint[3], score = -2.0;
    GetClientEyePosition(c, eye);
    GetAngleVectors(angles, viewDir, NULL_VECTOR, NULL_VECTOR);
    bool found = false;
    int target = 0;
    // Any living enemy on a real team counts: BOTs and real players alike.
    for (int i = 1; i <= MaxClients; i++)
    {
        if (!IsClientInGame(i) || !IsPlayerAlive(i) || GetClientTeam(i) < 2 || GetClientTeam(i) == GetClientTeam(c))
        {
            continue;
        }
        GetClientEyePosition(i, point);
        point[2] -= 2.0;
        Handle trace = TR_TraceRayFilterEx(eye, point, MASK_SHOT, RayType_EndPoint, Filter, c);
        bool visible = TR_GetEntityIndex(trace) == i || TR_GetFraction(trace) > 0.99;
        delete trace;
        if (!visible)
        {
            continue;
        }
        MakeVectorFromPoints(eye, point, dir);
        NormalizeVector(dir, dir);
        // Stay inside the original on-screen cone; never turn around for hidden targets.
        if (GetVectorDotProduct(startDir[c], dir) < 0.707107)
        {
            continue;
        }
        float dot = GetVectorDotProduct(viewDir, dir);
        if (dot > score)
        {
            score = dot;
            bestPoint = point;
            found = true;
            target = i;
        }
    }
    if (!found)
    {
        selected[c] = 0;
        return Plugin_Continue;
    }
    selected[c] = GetClientUserId(target);
    MakeVectorFromPoints(eye, bestPoint, dir);
    GetVectorAngles(dir, angles);
    angles[2] = 0.0;
    // Normalize unsigned pitch before recoil compensation and clamping.
    while (angles[0] > 180.0) angles[0] -= 360.0;
    while (angles[0] < -180.0) angles[0] += 360.0;
    // CSS applies twice the player's punch angle to bullet direction.
    float punch[3];
    if (HasEntProp(c, Prop_Send, "m_vecPunchAngle"))
    {
        GetEntPropVector(c, Prop_Send, "m_vecPunchAngle", punch);
    }
    else if (HasEntProp(c, Prop_Data, "m_vecPunchAngle"))
    {
        GetEntPropVector(c, Prop_Data, "m_vecPunchAngle", punch);
    }
    angles[0] -= 2.0 * punch[0];
    angles[1] -= 2.0 * punch[1];
    if (angles[0] > 89.0) angles[0] = 89.0;
    if (angles[0] < -89.0) angles[0] = -89.0;
    while (angles[1] > 180.0) angles[1] -= 360.0;
    while (angles[1] < -180.0) angles[1] += 360.0;

    TeleportEntity(c, NULL_VECTOR, angles, NULL_VECTOR);
    return Plugin_Changed;
}
