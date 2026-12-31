#include "../src/options.h"
#include <cassert>
#include <cstdio>
int main(){
 GuardChoices state;
 assert(!state.watcher && !state.files);
 int cases=0;
 for(int mask=0;mask<4;mask++){
  state.watcher=(mask&1)!=0;state.files=(mask&2)!=0;
  for(int action=1;action<=6;action++){
   int passed=state.flags(action);
   assert(passed==((action==1||action==4)?mask:0));
   for(int n=0;n<3;n++)for(int cow=0;cow<2;cow++){
    assert(validRequest(action,passed,n,cow)==(action!=4||state.watcher));
    assert(validRequest(action,mask,n,cow)==(mask==0?action!=4:action==1||(action==4&&state.watcher)));
    cases++;
   }
  }
 }
 state={};
 assert(!state.watcher && !state.files);
 assert(!validRequest(0,0,0,0)&&!validRequest(7,0,0,0));
 assert(!validRequest(1,-1,0,0)&&!validRequest(1,4,0,0));
 assert(!validRequest(1,0,3,0)&&!validRequest(1,0,0,2));
 printf("%d guard routing combinations passed\n",cases);
}
