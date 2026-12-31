#define UNICODE
#define _UNICODE
#include <windows.h>
#include <stdio.h>
#include "panel.h"
#include "agenda.h"
#include "agent.h"
#include "companion.h"

enum { NEW_RULE=AGENDA_FIRST, PREVIOUS_PAGE, NEXT_PAGE, FOLLOW_NOTE, PIN_NOTE, TRY_NOTE,
       TOGGLE_RULE=510, EDIT_RULE=520, PLAY_RULE=530, DELETE_RULE=540, PER_PAGE=5 };
static const wchar_t *stored=L"ReminderRules1", *position=L"PinSpeech";
static WireRule *rules;
static int total,first;
static BOOL pinned;
static wchar_t titles[5][128],bodies[5][512];
const wchar_t *rule_string(int id,BOOL body,const wchar_t *text) {
    if(id<1 || id>5) return text;
    const wchar_t *preset=body?bodies[id-1]:titles[id-1];
    return !wcscmp(text,preset)?tr(preset):text;
}

BOOL agenda_pinned(void) {return pinned;}
int agenda_count(void) {return total;}

static BOOL apply(WireRule *items,int n,BOOL persist) {
    if(!exchange(RULES_START,0,NULL,0)) return FALSE;
    int accepted=0;
    for(int i=0;i<n;++i) {
        WireRule *r=&items[i];
        if(r->id==INT_MAX || (accepted && r->id<=items[accepted-1].id)) {
            if(persist) return FALSE;
            continue;
        }
        r->title[ARRAYSIZE(r->title)-1]=0;
        r->body[ARRAYSIZE(r->body)-1]=0;
        // Restore records independently. Edits still validate the entire list before saving.
        if(persist) {
            if(!exchange(RULES_ADD,0,r,sizeof(*r))) return FALSE;
        } else if(!pet_exchange(RULE_RESTORE,0,0,r,sizeof(*r),r,sizeof(*r))) continue;
        if(accepted!=i) items[accepted]=*r;
        ++accepted;
    }
    if(n && !accepted) return FALSE;
    if(persist && !save_data(stored,items,n*sizeof(*items))) return FALSE;
    if(!exchange(RULES_APPLY,0,NULL,0)) return FALSE;
    free(rules);
    rules=items; total=accepted;
    if(first>=total) first=total?((total-1)/PER_PAGE)*PER_PAGE:0;
    return TRUE;
}
void agenda_load(HWND owner) {
    load_data(position,&pinned,sizeof(pinned));
    pinned=pinned==1;
    WireRule defaults;
    for(int i=0;i<5;i++) if(rule_default(i,&defaults)) {
        lstrcpynW(titles[i],defaults.title,ARRAYSIZE(titles[i]));
        lstrcpynW(bodies[i],defaults.body,ARRAYSIZE(bodies[i]));
    }
    DWORD bytes=stored_bytes(stored);
    // Empty and absent catalogs have distinct meanings: users may delete all presets.
    if(bytes%sizeof(WireRule)==0) {
        WireRule *list=calloc(1,bytes?bytes:1);
        if(list && load_data(stored,list,bytes) && apply(list,bytes/sizeof(*list),FALSE)) return;
        free(list);
    }
    WireRule *initial=calloc(5,sizeof(*initial));
    if(!initial) return;
    for(int i=0;i<5;i++) rule_default(i,&initial[i]);
    if(!apply(initial,5,FALSE)) free(initial);
}
void agenda_close(void) {
    close_editor();
    free(rules);rules=NULL;total=first=0;
}
BOOL agenda_save(int index,const WireRule *rule) {
    if(index<0 || index>total || (index==total && !rule)) return FALSE;
    int n=total+(index==total?1:rule?0:-1);
    if((size_t)n>MAXDWORD/sizeof(*rules)) return FALSE;
    WireRule *copy=calloc(n?n:1,sizeof(*rules));
    if(!copy) return FALSE;
    if(index>0) memcpy(copy,rules,index*sizeof(*copy));
    if(rule) copy[index]=*rule;
    if(index<total-1) memcpy(copy+index+(rule!=NULL),rules+index+1,(total-1-index)*sizeof(*rules));
    if(!apply(copy,n,TRUE)) {
        free(copy);
        MessageBoxW(panel,tr(L"无法保存，请检查提醒内容和用户权限。"),L"Mikan",MB_ICONWARNING);
        return FALSE;
    }
    if(rule) first=(index/PER_PAGE)*PER_PAGE;
    settings_refresh();
    return TRUE;
}

static void rule_row(int i,int y) {
    const WireRule *r=&rules[first+i];
    int x=L+44;
    box(L,y+11,36,21,12,r->enabled?accent:0xffc2c4bf);
    box(L+(r->enabled?18:3),y+14,15,15,8,white);
    hit(TOGGLE_RULE+i,L,y,39,43);
    wchar_t summary[96];
    if(!r->cycle) swprintf(summary,96,tr(L"每 %d 分钟"),r->interval);
    else swprintf(summary,96,L"%ls  %02d:%02d%ls",tr(r->cycle==1?L"每天":L"每周"),
                  r->times[0]/60,r->times[0]%60,r->timeCount>1?L" …":L"");
    raw_label(rule_string(r->id,FALSE,r->title),x,y,167,22,14,1,0,ink);
    raw_label(summary,x,y+21,137,20,12,0,0,muted);
    if(r->sticky) label(L"强提醒",x+128,y+21,53,20,11,1,1,accent);
    const wchar_t *actions[]={L"试播",L"编辑",L"删除"};
    int ids[]={PLAY_RULE+i,EDIT_RULE+i,DELETE_RULE+i};
    for(int j=0;j<3;j++) {
        int a=L+219+44*j;
        label(actions[j],a,y+4,44,35,12,j<2,1,j<2?accent:muted);
        hit(ids[j],a,y+4,44,35);
    }
    box(L,y+42,RW,1,0,track);
}
void agenda_paint(void) {
    if(agent_page()) {agent_paint();return;}
    label(L"日程提醒",L,88,117,30,15,1,0,ink);
    if(total>PER_PAGE) {
        wchar_t pages[40];
        swprintf(pages,40,L"%d / %d",first/PER_PAGE+1,(total+PER_PAGE-1)/PER_PAGE);
        label(pages,L+140,87,59,30,12,0,1,ink);
        label(L"‹",L+109,86,30,30,20,1,1,first?accent:muted);
        label(L"›",L+199,86,30,30,20,1,1,first+PER_PAGE<total?accent:muted);
        if(first) hit(PREVIOUS_PAGE,L+109,86,30,30);
        if(first+PER_PAGE<total) hit(NEXT_PAGE,L+199,86,30,30);
    }
    action(NEW_RULE,L"＋ 新建",L+244,85,106,FALSE);
    for(int i=0;i<PER_PAGE && i+first<total;i++) rule_row(i,124+43*i);
    if(!total) label(L"新建提醒，让小猫按时来找你。",L,152,RW,32,14,0,1,muted);
    const wchar_t *place[]={L"跟随猫咪",L"始终右上角"};
    label(L"出现位置",L,346,98,34,14,1,0,ink);
    segmented(place,FOLLOW_NOTE,2,pinned,L+101,346,RW-101,34,13);
    label(pinned?L"固定显示在右上角，猫咪留在原处。":L"先跳下来再说。只在任务栏时原地说。",L,380,RW,26,12,0,0,muted);
    action(TRY_NOTE,L"发送测试消息",L,414,164,FALSE);
    action(LINK_PAGE,L"Agent 协同 ›",L+176,414,174,agent_enabled());
}
void agenda_command(int id) {
    if(id==LINK_TEST) id=TRY_NOTE;
    if(id>=LINK_PAGE) {agent_command(id);return;}
    if(id==FOLLOW_NOTE || id==PIN_NOTE) {
        BOOL value=id==PIN_NOTE;
        if(save_data(position,&value,sizeof(value))) pinned=value;
        else MessageBoxW(panel,tr(L"无法保存，请检查提醒内容和用户权限。"),L"Mikan",MB_ICONWARNING);
        return;
    }
    if(id==PREVIOUS_PAGE && first) { first-=PER_PAGE; return; }
    if(id==NEXT_PAGE && first+PER_PAGE<total) { first+=PER_PAGE; return; }
    if(id==NEW_RULE || id==TRY_NOTE) {
        WireRule item={0};
        if(!rule_default(0,&item)) return;
        item.id=total?max(6,rules[total-1].id+1):6;
        if(id==TRY_NOTE) {
            item.id=INT_MAX;
            lstrcpynW(item.title,tr(L"小猫传话"),ARRAYSIZE(item.title));
            lstrcpynW(item.body,tr(L"喵，抬头看看我，休息一会儿吧。"),ARRAYSIZE(item.body));
            exchange(RULE_DEMO,0,&item,sizeof(item));
        } else {
            item.enabled=1;
            lstrcpynW(item.title,tr(L"新提醒"),ARRAYSIZE(item.title));
            item.body[0]=0;item.action=6;
            edit_rule(total,&item);
        }
        return;
    }
    int index=first+id%10;
    if(index>=total) return;
    WireRule r=rules[index];
    switch(id-id%10) {
    case TOGGLE_RULE: r.enabled=!r.enabled;agenda_save(index,&r);break;
    case EDIT_RULE: edit_rule(index,&r);break;
    case DELETE_RULE:
        if(MessageBoxW(panel,tr(L"删除这条提醒吗？"),r.title,MB_YESNO|MB_DEFBUTTON2|MB_ICONQUESTION)==IDYES)
            agenda_save(index,NULL);
        break;
    case PLAY_RULE: exchange(RULE_DEMO,0,&r,sizeof(r));break;
    }
}
