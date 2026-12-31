#pragma once
// One-shot choices, not preferences loaded from a previous session.
struct GuardChoices {
    bool watcher=false;
    bool files=false;
    int flags(int action) const {
        return (action==1 || action==4) ? (watcher?1:0) | (files?2:0) : 0;
    }
};
inline bool validRequest(int action,int mask,int durationIndex,int cowork){
    if(action<1||action>6||durationIndex<0||durationIndex>=3||mask<0||mask>3||cowork<0||cowork>1)return false;
    if(action==4)return (mask&1)!=0;
    return action==1||mask==0;
}
