// Translated from Sources/Lyridoodle/Form.swift and Coat.swift by Tools/shader.py.
export default String.raw`precision highp float;precision highp int;
#define saturate(x) clamp(x,0.,1.)
float slope_(float a,float b,float x){float t=clamp((x-a)/(b-a),0.,1.);return t*t*(3.-2.*t);}
struct Bone { vec4 a,b; };
struct Ear { vec4 root,axis,face,bend; };
struct Skull {
    vec4 forward,up,side;
    vec4 mood;   
    vec4 lids;   
    vec4 gaze;   
    vec4 level;  
    Ear ear[2];
};
uniform Bone b[25];uniform Skull k;uniform vec4 info,face,paint;uniform float tall;out vec4 color_;
#define UNIT (dog?.139:.135)
float join(float a,float b,float w) {
    float f=saturate(.5+.5*(b-a)/w);
    return mix(b,a,f)-w*f*(1.-f);
}
float carve(float a,float b,float w) {return -join(-a,b,w);}
float stroke(vec3 p,vec4 a,vec4 b) {
    vec3 v=b.xyz-a.xyz,q=p-a.xyz;
    float d=b.w-a.w,k=dot(v,v);
    float t=dot(q,v)/max(k,.001);
    float side=length(q-v*t);
    t=saturate(t+d*side*inversesqrt(max(.001,k*(k-d*d))));
    return length(q-t*v)-mix(a.w,b.w,t);
}
float rod(vec3 p,Bone b) {return stroke(p,b.a,b.b);}
float egg(vec3 p,vec3 r) {
    float k=length(p/r);
    return k*(k-1.)/max(length(p/(r*r)),1e-4);
}
float soft(float x,float w) {return 1.-slope_(-w,w,x);}
float scallop(float x) {float s=sin(3.14159*x);return sqrt(abs(s)+.0004);}
vec3 faceSpace(vec3 p) {
    p-=b[15].a.xyz;
    vec3 q=vec3(dot(p,k.forward.xyz),dot(p,k.up.xyz),dot(p,k.side.xyz))/UNIT;
    float s=max(0.,q.x-(dog?40.:20.));
    q.y-=k.gaze.w*s*s*(dog?.5/90.:.5/70.);
    return q;
}
#define RIM (dog?vec3(63.5,5.4,34.6):vec3(51.5,2.6,33.3))
#define SOCKET (dog?vec3(.924,.050,.379):vec3(.896,.045,.442))
#define BALL 44.4
#define SUNK (dog?39.4:40.4)
#define EYE (RIM-SOCKET*SUNK)
#define APERTURE (dog?17.5:16.9)
vec3 eyeSpace(vec3 q) {
    vec3 n=SOCKET;
    vec3 v=vec3(q.xy,abs(q.z))-EYE;
    vec3 out_=normalize(vec3(-n.z,0.,n.x));
    return vec3(dot(v,out_),dot(v,cross(out_,n)),length(v));
}
float eyeRound(vec3 e) {
    vec2 v=e.xy*vec2(dog?.92:.86,1.);
    float x=v.x/APERTURE, t=max(x,0.);
    v.y+=(dog?2.1:4.2)*t*t;
    v.y*=1.+(dog?.07:.18)*x*x;
    v.y+=min(v.y,0.)*(dog?.06:.17);
    return length(v);
}
float lipLine(float z,float open) {
    float a=abs(z);
    if(dog)return mix(-41.,-37.4,open)+.010*z*z;
    return -31.2+(a<9.?.029:.030)*(a-9.)*(a-9.);
}
float mouthAt(vec3 q,float open) {
    float w=dog?21.2:mix(11.,15.,open),h=max(.01,open)*(dog?21.5:17.);
    float top=lipLine(q.z,open);
    vec2 v=vec2(q.z,q.y-top);
    vec2 oval=vec2(v.x*(1.+.06*saturate(-v.y/h)),v.y);
    float bowl=(length(oval/vec2(w,h))-1.)*min(w,h);
    return -join(-bowl,-v.y,2.2*saturate(open*4.));
}
float cone0(vec3 q) {
    vec3 c=q*vec3(1.,1.,.76);
    return stroke(c,vec4(50.,-17.,0.,25.5),vec4(119.,-15.,0.,14.7));
}
struct Field {
    float trunk,leg,paw,tail,tool,head,eye,ear,nose,mouth;
    float along,span,rise;   
    vec3 pad;              
    int side;
};
void sculptHead(vec3 q,inout Field f) {
    vec3 m=vec3(q.xy,abs(q.z));
    float open=k.mood.x,d;
    vec3 e=eyeSpace(q);
    float rr=eyeRound(e);
    float raise=q.z<0.?k.lids.z:k.lids.w;
    float past=max(0.,e.x-17.);
    vec3 facet=vec3(q.xy,dog?m.z:sqrt(q.z*q.z+90.));
    float side=dot(facet-RIM,SOCKET)-(dog?2.0:1.8)-min((dog?.014:.007)*past*past,20.);
    if(dog) {
        d=egg(q-vec3(-2.,1.,0.),vec3(74.29,70.5,74.97));
        d=carve(d,-side,9.);
        d=join(d,egg(q-vec3(26.5,-30.9-2.*open,0.),vec3(61.03,41.31,55.88)),12.);
        d=join(d,egg(q-vec3(71.,-41.-2.*open,0.),vec3(30.,18.4+4.2*open,32.)),12.);
        vec3 c=q*vec3(1.,1.,.74);
        float cone=stroke(c,vec4(44.,-15.,0.,19.5),vec4(112.,-13.4,0.,11.8));
        cone=join(cone,egg(q-vec3(91.,-21.,0.),vec3(27.,14.5,26.5)),10.);
        d=join(d,cone,15.);
    } else {
        d=egg(q-vec3(-3.,4.,0.),vec3(67.,61.,69.));
        d=join(d,stroke(m,vec4(3.,-10.,0.,53.),vec4(-7.,-20.,76.,15.)),22.);
        d=carve(d,-side,12.);
        d=join(d,egg(q-vec3(4.,-27.5+14.*k.gaze.w,0.),vec3(50.,36.,78.)),24.);
        vec3 v=q*vec3(1.,1.,.80);
        float snout=stroke(v,vec4(38.,-13.,0.,24.),vec4(80.,-15.,0.,11.8));
        snout=join(snout,egg(m-vec3(69.,-21.5,8.),vec3(17.5,12.2,16.)),8.);
        snout=join(snout,egg(q-vec3(37.,-29.,0.),vec3(38.,19.,35.)),10.);
        d=join(d,snout,12.);
    }
    if(rr<50.) {
        float above=slope_(-6.,12.,e.y);
        float fold=rr-APERTURE-4.8,brow=rr-APERTURE-13.-2.5*raise;
        float apart=slope_(-15.,3.,e.x),aside=dog?1.:1.-.85*slope_(2.,24.,e.x);
        d-=above*aside*(1.6*exp(-fold*fold*.085)+(dog?2.7:2.6)*apart*exp(-brow*brow*.019));
    }
    f.mouth=mouthAt(q,open);
    float deep=dog?2.6:6.;
    if(open>.03 && q.x>(dog?52.:36.)) {
        float floor=-d-deep*slope_(.03,.4,open);
        d=carve(d,max(f.mouth,floor),1.7);
    }
    if(!dog) {
        float a=abs(q.z);
        float line=length(vec2(max(0.,a-23.),q.y-lipLine(min(a,23.),0.)));
        line=min(line,length(vec2(q.z,q.y-clamp(q.y,-28.5,-17.))));
        if(plush)d+=1.05*exp(-line*line*.245)*step(30.,q.x);
    }
    float shut=slope_(.55,1.,1.-(k.lids.x-k.lids.y)/2.5);
    d=carve(d,max(rr-APERTURE+.1,4.-dot(m-EYE,SOCKET))+34.*shut,2.2);
    d-=2.4*shut*exp(-rr*rr*.0045)*step(0.,q.x);
    f.head=d;
    f.eye=max(e.z-BALL,rr-APERTURE-.8)+9.*shut;
}
vec3 earSpace(vec3 q,Ear e) {
    vec3 v=q-e.root.xyz;
    float l=dot(v,e.axis.xyz),s=saturate(l/e.root.w);
    v-=e.bend.xyz*s*s;
    return vec3(l,dot(v,cross(e.axis.xyz,e.face.xyz)),dot(v,e.face.xyz));
}
float leaf(float x) {float w=saturate(1.-.82*(x-.42)*(x-.42));return 9.*w*w;}
float earAt(vec3 q,Ear e) {
    vec3 c=earSpace(q,e);
    float L=e.root.w;
    if(dog) {
        c.z+=.0035*c.y*c.y;
        float x=c.x/L-.52,w=saturate(1.-.9*x*x);
        return (stroke(c*vec3(1.,1.,1.278),vec4(0.,0.,0.,20.55),vec4(L,0.,0.,44.8))-7.*w*w)*.70;
    }
    c.z+=.0042*c.y*c.y;
    float swell=leaf(c.x/L);
    float outer=(stroke(c*vec3(1.,1.,1.7),vec4(0.,0.,0.,41.56),vec4(L,0.,0.,15.5))-swell)*.60;
    if(outer>14.)return outer;
    float cup=stroke(vec3(c.xy,(c.z-37.-14.*saturate(1.-.9*c.x/L))*1.25),vec4(13.,0.,0.,21.5),vec4(L-8.,0.,0.,4.5))-swell;
    return carve(outer,cup*.74,4.);
}
vec3 spine(vec3 p,inout vec3 v,inout float t) {
    vec3 A=b[12].a.xyz,C=b[13].b.xyz,M=2.*b[12].b.xyz-.5*(A+C);
    t=(p.x-A.x)/(C.x-A.x);
    float s=saturate(t),u=1.-s;
    vec3 c=A*u*u+M*2.*u*s+C*s*s;
    v=p-c;
    return c;
}
Field sampleAt(vec3 p) {
    Field f;
    vec3 v;float t;
    spine(p,v,t);
    float s=saturate(t),u=1.-s;
    float r=b[12].a.w*u*(1.-2.*s)+b[12].b.w*4.*s*u+b[13].b.w*s*(2.*s-1.);
    float d=length(v*vec3(1.,1.,dog?.88:.84))-r;
    f.span=t;f.rise=v.y/UNIT;
    d=join(d,rod(p,b[14]),2.8);
    f.leg=50.;f.paw=50.;f.pad=vec3(50.);
    if(p.y<24.) {
        for(int i=0;i<12;i+=3) {
            float away=max(abs(p.x-b[i].a.x)-15.,abs(p.z-b[i].a.z)-11.);
            if(away>4.){f.leg=min(f.leg,away);continue;}
            vec3 w=p-b[i+2].a.xyz,toe=b[i+2].b.xyz-b[i+2].a.xyz;
            float spread=.37*sign(b[i+2].a.z);
            w.xz=vec2(w.x*.929+spread*w.z,w.z*.929-spread*w.x);
            vec2 dir=normalize(toe.xy);
            w=vec3(dot(w.xy,dir),dot(w.xy,vec2(-dir.y,dir.x)),w.z);
            float foot=egg(w-vec3(.92,-.32,0.),dog?vec3(3.22,2.43,2.92):vec3(3.06,2.41,2.72));
            foot=carve(foot,w.y+b[i+2].a.w,1.0);
            if(plush) {
                float toes=abs(w.z)-(.68+.067*w.x);
                foot+=.25*exp(-toes*toes*16.)*slope_(1.4,2.85,w.x);
            }
            float leg=join(rod(p,b[i]),rod(p,b[i+1]),1.35);
            leg=join(leg,foot,1.34);
            if(leg<f.leg)f.pad=w;
            f.leg=min(f.leg,leg);
            f.paw=min(f.paw,foot);
        }
    }
    f.trunk=join(d,f.leg,3.1);
    vec4 root=b[16].a,bend=b[19].a,tip=b[22].b;
    root.w=bend.w=dog?8.2:9.6;tip.w=dog?8.2:6.;
    f.tail=min(stroke(p,root,bend),stroke(p,bend,tip));
    f.tool=50.;f.along=0.;
    if(f.tail<4.) {
        f.tail=40.;
        for(int i=16;i<(dog?22:23);i++) {
            f.tail=join(f.tail,rod(p,b[i]),dog?1.4:(i>20?1.6:2.6));
        }
        if(dog) {
            vec3 end=b[22].b.xyz,axis=normalize(end-b[20].b.xyz),q=p-end;
            axis=normalize(mix(axis,k.level.xyz,k.mood.w));
            float l=dot(q,axis),s=length(q-axis*l),R=b[22].b.w;
            f.along=l;
            float dome=.010*s*s*(1.-k.mood.w),W=.5*(R+4.6);
            vec2 c=vec2(s-R+3.0+.07*max(0.,l),abs(l+W-R+dome)-W+3.0);
            float rubber=length(max(c,0.))+min(max(c.x,c.y),0.)-3.0;
            c=vec2(abs(s-R+.6)-.85,abs(l+4.4)-1.42)+.45;
            float collar=length(max(c,0.))+min(max(c.x,c.y),0.)-.45;
            f.tool=min(rubber,collar);
        }
    }
    vec3 q=faceSpace(p);
    float away=(length(q-(dog?vec3(31.,-6.,0.):vec3(8.,-4.,0.)))-(dog?122.:112.))*UNIT;
    f.head=away;f.eye=f.mouth=away+4.;
    vec3 button=p-b[15].b.xyz;
    f.nose=length(button)-1.74;
    if(f.nose<1.) {
        vec3 v=vec3(dot(button,k.forward.xyz),dot(button,k.up.xyz),dot(button,k.side.xyz))/UNIT;
        if(!dog)v.z*=1.+.030*max(0.,-v.y+3.);
        f.nose=egg(v,dog?vec3(10.8,10.8,11.8):vec3(8.2,8.8,12.8))*UNIT*.88;
    }
    if(away<3.) {
        sculptHead(q,f);
        f.head*=UNIT/(1.+.3*k.gaze.w);f.eye*=UNIT;f.mouth*=UNIT;
    }
    float e[2];
    for(int i=0;i<2;i++) {
        Ear ear=k.ear[i];
        vec3 mid=ear.root.xyz+(ear.axis.xyz*ear.root.w+ear.bend.xyz)*(dog?.58:.32);
        e[i]=length(q-mid)-(dog?80.:78.);
        if(e[i]<22.)e[i]=earAt(q,ear);
    }
    f.ear=min(e[0],e[1])*UNIT;
    f.side=e[1]<e[0]?1:0;
    return f;
}
float mass(vec3 p) {
    vec3 v;float t;
    spine(p,v,t);
    float d=length(v*vec3(1.,1.,.82))-b[12].b.w;
    d=min(d,rod(p,b[14]));
    vec3 q=faceSpace(p);
    float h=min(length(q)-(dog?74.:60.),egg(q-vec3(dog?34.:8.,dog?-33.:-20.,0.),dog?vec3(65.,42.,62.):vec3(58.,42.,84.)));
    h=min(h,stroke(q,vec4(40.,-15.,0.,24.),vec4(dog?131.:84.,-12.,0.,11.)));
    d=min(d,h*UNIT);
    for(int j=0;j<12;j+=3)d=min(d,stroke(p,b[j].a,b[j+2].a));
    for(int j=17;j<23;j+=2)d=min(d,rod(p,b[j]));
    return min(d,min(earAt(q,k.ear[0]),earAt(q,k.ear[1]))*UNIT);
}
float shape(Field f) {
    float d=join(f.trunk,f.tail,dog?4.4:1.8);
    d=join(d,f.head,.7);
    d=join(d,f.ear,dog?.12:.8);
    return min(min(d,f.tool),min(f.eye,f.nose));
}
float field(vec3 p) {return shape(sampleAt(p));}
struct Dye { vec3 dark,mid,lit; };
Dye blend(Dye a,Dye b,float t) {
    return Dye(mix(a.dark,b.dark,t),mix(a.mid,b.mid,t),mix(a.lit,b.lit,t));
}
const Dye brown=Dye(vec3(0.36863,0.09412,0.03137),vec3(0.60392,0.21176,0.09020),vec3(0.82353,0.37255,0.21569));
const Dye yellow=Dye(vec3(0.84314,0.40000,0.02353),vec3(0.97255,0.58039,0.03529),vec3(1.00000,0.71373,0.19216));
const Dye cream=Dye(vec3(0.86667,0.62353,0.43922),vec3(0.97255,0.81176,0.65882),vec3(1.00000,0.92157,0.82745));
const Dye orange=Dye(vec3(0.74510,0.24706,0.01569),vec3(0.94902,0.43922,0.07059),vec3(1.00000,0.59216,0.20392));
const Dye pink=Dye(vec3(0.72549,0.25098,0.30588),vec3(0.94118,0.45490,0.47059),vec3(0.98824,0.62745,0.62745));
const vec3 lash=vec3(0.16863,0.07451,0.05490);
vec4 pile(vec3 x,vec3 n) {
    vec3 q=x*.76;
    q+=1.25*sin(q.yzx*.93+vec3(0.,2.,4.))+.62*sin(q.zxy*1.61+vec3(1.,5.,3.));
    vec3 a=vec3(1.1,.32,-.65),b=vec3(-.55,1.17,.35),c=vec3(.38,.64,1.1);
    vec3 t=vec3(dot(q,a),dot(q,b),dot(q,c));
    vec3 s=sin(t),cs=cos(t);
    float wave=2.78*(s.x+.79*s.y+.64*s.z)+.38*sin(1.9*t.z+1.3*t.y);
    vec3 slope=(cs.x*a+.79*cs.y*b+.64*cs.z*c)*cos(wave);
    slope-=n*dot(n,slope);
    float strand=.62*sin(wave)+.38*sin(2.25*wave+1.45*t.y+t.z);
    float curl=.22+.78*slope_(-.55,.75,sin(1.55*t.x-2.1*t.z+1.2*s.y)+.35*cs.x);
    float loft=.5+.40*strand*curl+.05*s.x+.04*cs.z;
    return vec4(slope*.66*curl,saturate(loft));
}
Dye faceDye(vec3 q,float aa,float ruffle) {
    float a=abs(q.z);
    Dye d;
    if(dog) {
        float edge=q.y+23.5-22.*(1.-slope_(5.,37.,a))+.10*max(0.,30.-q.x);
        edge=join(edge,cone0(q)-.8,22.);
        edge=min(edge,77.-q.x);
        d=blend(brown,cream,soft(edge+ruffle,aa)*slope_(-20.,-8.,q.x));
    } else {
        float back=a+.7*max(0.,-4.-q.x);
        float edge=-2.-.0029*back*back-5.1*slope_(9.,30.,a)*(1.-slope_(38.,64.,a));
        d=blend(orange,cream,soft(q.y-edge+ruffle,aa+9.*(1.-slope_(4.,24.,a)))*slope_(-5.,5.,q.x+26.+.6*min(0.,q.y+22.)*slope_(34.,62.,a)));
    }
    return d;
}
float lashAt(vec3 q,float aa) {
    vec3 e=eyeSpace(q);
    float rim=eyeRound(e)-APERTURE-mix(-1.4,dog?1.55:1.8,slope_(-5.,14.,e.y));
    vec2 a=vec2(18.,-1.2),b=dog?vec2(20.5,-2.):vec2(25.5,-4.8);
    vec2 v=e.xy-a,w=b-a;
    float t=saturate(dot(v,w)/dot(w,w));
    if(!dog)rim=min(rim,length(v-w*t)-mix(3.,.46,t));
    float gap=k.lids.x-k.lids.y;
    float open=dog?slope_(.2,1.3,gap):slope_(1.0,1.2,gap);
    float x=e.x/APERTURE*(dog?.86:.80),arc=(.42-.90*k.mood.y+.35*k.mood.z)*(1.-x*x);
    float line=length(vec2(max(0.,abs(x)-.80)*APERTURE*1.2,e.y-APERTURE*(.5*(k.lids.x+k.lids.y)+arc)));
    float closed=soft(line-max(1.9,.45*aa),aa)*(dog?slope_(.45,.1,gap):slope_(1.2,1.0,gap));
    return max(soft(rim,aa)*open,closed)*step(dog?20.:8.,q.x);
}
Dye earDye(vec3 c,Ear e,float aa,float ruffle) {
    float L=e.root.w;
    if(dog) {
        float edge=L-6.+16.*scallop(c.y/47.+.38);
        return blend(brown,yellow,soft(edge-c.x+ruffle,aa));
    }
    float s=saturate(c.x/L);
    float cup=stroke(vec3(c.xy,0.),vec4(16.,0.,0.,20.5),vec4(L-10.,0.,0.,3.5))-leaf(c.x/L);
    return blend(brown,cream,soft(cup+ruffle,aa+.6)*slope_(-2.,2.,c.z+.0042*c.y*c.y+mix(24.,9.,s)));
}
Dye bodyDye(vec3 p,Field f,float aa,float ruffle) {
    vec3 chest=b[13].b.xyz;
    float limb=soft(f.leg-f.trunk-.35,.5);
    float front=(p.x-chest.x)/UNIT,z=p.z/UNIT;
    Dye d;if(dog)d=yellow;else d=orange;
    if(dog) {
        float t=f.span,u=1.-t;
        float edge=-1.+26.*u*u-13.*scallop(t*3.05-.55)+.0012*z*z;
        float back=max(edge-f.rise,-12.-t*175.+.010*(f.rise-36.)*(f.rise-36.));
        d=blend(d,brown,soft(back+ruffle,aa));
    } else {
        float belly=max(f.rise+31.-.004*z*z,front+26.);
        d=blend(d,cream,soft(max(belly,limb*20.-6.)+ruffle,aa));
    }
    vec2 drop=dog?vec2(z,f.rise+14.)/vec2(48.,66.):vec2(z,min(0.,f.rise-10.))/vec2(42.,62.);
    vec2 neck=normalize(b[14].b.xy-b[14].a.xy),way=p.xy-b[14].a.xy;
    if(!dog)front=min(front,(way.x*neck.y-way.y*neck.x)/UNIT+26.);
    float bib=max((dog?20.:16.)-front,(length(drop)-1.)*(dog?48.:42.));
    d=blend(d,cream,soft(bib+ruffle,aa)*(1.-limb));
    float sock=max(f.pad.y-(dog?1.82:1.78),length(f.pad-vec3(.8,0.,0.))-4.7)/UNIT+.5*ruffle;
    return blend(d,brown,soft(sock,aa+1.4)*soft(f.leg-f.trunk-.9,.3));
}
float fromTip(vec3 p) {
    float sum=1e-9,at=0.,run=0.;
    for(int i=22;i>15;i--) {
        vec3 v=b[i].a.xyz-b[i].b.xyz,w=p-b[i].b.xyz;
        float l=length(v),t=dot(w,v)/(l*l),c=clamp(t,i==22?-1.:0.,1.);
        float d=length(w-v*c)-mix(b[i].b.w,b[i].a.w,saturate(t));
        float near=exp(-3.*(d+2.));
        sum+=near;at+=near*(run+c*l);
        run+=l;
    }
    return at / (sum * UNIT) * clamp(33.5 / run, .94, 1.52);
}
Dye tailDye(vec3 p,vec3 pigment,float aa,float ruffle,inout float wet) {
    wet=0.;
    float l=fromTip(p);
    Dye paint=Dye(pigment*pigment*vec3(.62,.66,.80),pigment,mix(pigment,vec3(1.),.13));
    Dye d=blend(orange,cream,soft(l-140.+ruffle,aa+7.));
    wet=soft(l-78.+ruffle,aa+4.);
    return blend(d,paint,wet);
}
vec3 eyeColor(vec3 q,vec3 n,float aa,inout float fur) {
    vec3 e=eyeSpace(q);
    float side=q.z<0.?-1.:1.;
    vec3 look=normalize(vec3(k.gaze.xy,k.gaze.z*side));
    vec3 g=normalize(mix(SOCKET,look,.21)),out_=normalize(vec3(-g.z,0.,g.x));
    vec3 v=vec3(q.xy,abs(q.z))-EYE;
    vec2 u=vec2(dot(v,out_),dot(v,cross(out_,g)));
    float r=length(u);
    float radius=dog?16.2:15.95;
    float rim=eyeRound(e)-APERTURE;
    float top=slope_(-9.,13.,e.y);
    float border=slope_(-7.,1.2,rim);
    vec3 color=mix(vec3(1.00000,0.93333,0.84706),vec3(0.59216,0.36863,0.30196),.34*border+.20*top);
    float glow=slope_(-10.,13.,-u.y-.13*abs(u.x));
    vec3 iris=mix(vec3(0.21961,0.08627,0.03922),vec3(0.80784,0.43137,0.12549),glow);
    float fibers=sin(atan(u.y,u.x)*32.+.35*r);
    iris*=1.+.044*fibers*soft(aa-1.4,1.);
    iris=mix(iris,vec3(0.18824,0.07059,0.04314),slope_(radius-3.4,radius,r));
    iris=mix(iris,vec3(0.07451,0.05098,0.04706),soft(r-9.55,aa+.8));
    float irisMask=soft(r-radius,aa+.2);
    color=mix(color,iris,irisMask);
    color*=1.-.30*border*top;
    vec2 h=u-vec2(1.2,6.7);
    float oval=length(h*vec2(1.,1.12));
    float sky=slope_(.3,6.,u.y)*(1.-slope_(7.,17.,u.y));
    color=mix(color,vec3(0.59216,0.70588,0.82745),.21*sky*irisMask);
    float spark=soft(oval-4.1,aa+.44);
    vec3 highlight=mix(vec3(0.40000,0.53333,0.63922),vec3(0.92157,0.86667,0.81961),slope_(-3.7,3.6,h.y));
    color=mix(color,highlight,.85*spark);
    color+=.085*exp(-.018*oval*oval);
    float edge=soft(-rim-mix(-1.2,1.45,top),aa+.42);
    color=mix(color,lash,edge*mix(.21,.91,top));
    float x=e.x/APERTURE*(dog?.86:.80),arc=(.42-.90*k.mood.y+.35*k.mood.z)*(1.-x*x);
    float closing=saturate(1.-(k.lids.x-k.lids.y)/2.5);
    float high=e.y-APERTURE*(k.lids.x+arc*closing),low=APERTURE*(k.lids.y+arc*closing)-e.y;
    float lid=max(high,low),seam=soft(abs(lid)-mix(.9,1.7,closing),aa+.2);
    fur=soft(-lid,aa);
    float shut=slope_(.02,.10,closing);
    color=mix(color,lash,seam*shut);
    fur*=(1.-seam)*shut;
    return color;
}
vec3 tin(vec3 n,float l) {
    float band=.5+.5*n.x;
    float v=.50+.42*slope_(.05,.42,band)*(1.-slope_(.42,.74,band))
        +.20*slope_(.78,.96,band);
    vec3 c=mix(vec3(0.49412,0.41569,0.39216),vec3(0.95686,0.92549,0.90980),v);
    c*=.80+.22*slope_(-.4,.7,n.y);
    return c;
}
vec3 shadeAt(vec3 p,vec3 ray,float px) {
    float h=clamp(px*.28,.03,.13);
    Field f=sampleAt(p);
    float here=shape(f),near=1.;
    vec3 normal=vec3(0.);
    for(int i=0;i<(plush?4:3);i++) {
        vec3 s=i==3?normal*.9:vec3(i==0,i==1,i==2)*h;
        float d=field(p+s);
        if(i<3)normal[i]=d-here;
        if(i==2)normal=normalize(normal);
        if(i==3)near=saturate(.5+.5*d/.9);
    }
    vec3 q=faceSpace(p);
    vec3 right=normalize(cross(vec3(0.,1.,0.),ray));
    float aa=px*.72,au=aa/UNIT;
    float bodyD=min(f.trunk,f.tail);
    float onTool=dog?soft(f.tool-min(bodyD,min(f.head,f.ear)),aa*.6):0.;
    float onNose=soft(f.nose-min(f.head,f.ear),aa*.6);
    float onEye=soft(f.eye-min(min(f.head,f.ear),bodyD),aa*.6);
    float onEar=soft(f.ear-min(f.head,bodyD),aa*.6);
    float onHead=soft(f.head-bodyD,aa*.6);
    float onTail=soft(f.tail-f.trunk,aa*.6);
    vec3 c=earSpace(q,k.ear[f.side]);
    float detail=plush?1.-slope_(.10,.30,px):0.;
    float smoothSkin=dog?soft(cone0(q)-3.,3.)*(1.-onEar)*onHead:0.;
    float ruffle=0.,height=.5,gloss=0.;
    vec3 fuzzy=normal;
    if(plush && onNose<.9 && onTool<.9) {
        vec3 x,nn;
        if(onEar>.5){
            x=c+vec3(0.,0.,200.*float(f.side)+90.);
            Ear e=k.ear[f.side];
            vec3 m=vec3(dot(normal,k.forward.xyz),dot(normal,k.up.xyz),dot(normal,k.side.xyz));
            nn=vec3(dot(m,e.axis.xyz),dot(m,cross(e.axis.xyz,e.face.xyz)),dot(m,e.face.xyz));
            vec4 s=pile(x,nn);
            height=s.w;
            vec3 w=e.axis.xyz*s.x+cross(e.axis.xyz,e.face.xyz)*s.y+e.face.xyz*s.z;
            fuzzy=k.forward.xyz*w.x+k.up.xyz*w.y+k.side.xyz*w.z;
        } else if(onHead>.5) {
            nn=vec3(dot(normal,k.forward.xyz),dot(normal,k.up.xyz),dot(normal,k.side.xyz));
            vec4 s=pile(q,nn);
            height=s.w;
            fuzzy=k.forward.xyz*s.x+k.up.xyz*s.y+k.side.xyz*s.z;
        } else {
            x=onTail>.5?p-b[19].b.xyz:p-vec3(b[12].b.x,b[12].b.y,0.);
            if(f.leg<f.trunk+.4)x=f.pad+vec3(30.,0.,0.);
            vec4 s=pile(x/UNIT+300.,normal);
            height=s.w;
            fuzzy=s.xyz;
        }
        if(!dog && onTail>.5)gloss=soft(fromTip(p)-77.,4.);
        ruffle=(height-.5)*2.*detail;
        float amount=detail*(1.-.77*smoothSkin)*(1.-.75*gloss);
        fuzzy=normalize(normal+fuzzy*.27*amount);
        height=mix(.5,height,amount);
    }
    float feather=au+1.8*detail;
    float wet=0.;
    Dye d;if(dog)d=yellow;else d=orange;
    if(onHead*(1.-onEar)<1. && onEar<1.)d=bodyDye(p,f,feather,ruffle);
    if(!dog)d=blend(d,tailDye(p,paint.rgb,feather,ruffle,wet),onTail);
    d=blend(d,faceDye(q,feather,ruffle),onHead);
    d=blend(d,earDye(c,k.ear[f.side],feather,ruffle),onEar);
    wet*=onTail*(1.-onHead)*(1.-onEar);
    if(dog)d=blend(d,pink,onTool);
    vec3 pigment=paint.rgb;
    Dye nose;if(dog)nose=Dye(pigment*pigment*vec3(.55,.6,.75),pigment*.93,mix(pigment,vec3(1.),.18));else nose=Dye(vec3(0.66275,0.20392,0.24706),vec3(0.92549,0.38039,0.40784),vec3(0.97647,0.54902,0.54902));
    d=blend(d,nose,onNose);
    vec3 n=vec3(dot(fuzzy,right),fuzzy.y,dot(fuzzy,ray));
    vec3 flat_=vec3(dot(normal,right),normal.y,dot(normal,ray));
    float ndl=dot(n,normalize(vec3(-.36,.84,.42)));
    float seam=min(max(f.ear,f.head),max(min(f.head,f.ear),bodyD)+.25);
    vec3 L=normalize(right*(-.42)+vec3(0.,.80,0.)+ray*.45);
    float cast_=1.,wide=1.;
    for(int i=0;i<4;i++) {
        float span=float(i*i)*1.3+.9;
        float d=mass(p+(i==0?normal*3.4:normal*.35+span*L));
        if(i==0)wide=saturate(d/3.4);
        else cast_=min(cast_,2.*d/span);
    }
    float occlusion=mix(.46,1.,wide)*mix(.76,1.,slope_(.45,1.,near));
    occlusion*=mix(dog?.60:.72,1.,slope_(-.12,1.18,seam));
    if(!dog)occlusion=mix(occlusion,1.,.45*onEar);
    cast_=slope_(-.58,.85,cast_);
    float key=saturate((ndl+.38)/1.38);
    float sky=.5+.5*n.y;
    float tone=(.53*key*mix(.45,1.,cast_)+.29*sky+.17*saturate(n.z))*occlusion;
    tone+=.078*saturate(-n.y)*wide;
    vec3 color=mix(d.dark,d.mid,slope_(.04,.64,tone));
    color=mix(color,d.lit,slope_(.60,1.03,tone));
    color*=.78+.22*slope_(.03,.4,tone);
    float edge=pow(1.-saturate(flat_.z),3.);
    float downy=(1.-onNose)*(1.-onTool)*(1.-onEye)*(1.-.7*wet);
    float napLight=(.26+.74*sky)*occlusion;
    float sheen=pow(1.-saturate(flat_.z),1.65)*.23;
    color+=downy*(sheen+.044*key*key)*napLight*(d.lit*.74+.16);
    color+=downy*detail*(height-.46+.55*max(0.,height-.60))*(.150+.095*cast_)*(.48+.52*sky)*(.52+.48*color);
    color+=downy*saturate(-flat_.y)*(.048*wide)*vec3(1.,.64,.38);
    if(onHead>0. && onEar<1. && q.x>0.) {
        vec3 e=eyeSpace(q);
        float ring=eyeRound(e)-APERTURE;
        float fold=exp(-.068*ring*ring)*slope_(-10.,12.,e.y);
        color*=1.-vec3(.13,.19,.23)*fold*onHead*(1.-onEar);
    }
    if(dog && onTool>0.) {
        float ring=soft(f.along+2.9,aa)*onTool;
        color=mix(color,tin(flat_,f.along)*mix(.55,1.,occlusion),ring);
    }
    vec3 H=normalize(normalize(vec3(-.26,.8,.55))+vec3(0.,0.,1.));
    float spec=saturate(dot(flat_,H));
    color+=onNose*(.11*slope_(.66,1.,spec)+.134*slope_(.954,1.,spec)+.08*edge);
    color+=wet*(.10*slope_(.84,.99,spec)+.08*edge);
    color+=onTool*.085*slope_(.82,1.,spec);
    if(f.leg<f.trunk+.3 && f.pad.x>.6) {
        float groove=abs(abs(f.pad.z)-(.68+.067*f.pad.x))-.095;
        float toe=soft(groove,max(aa,.12))*slope_(.92,2.5,f.pad.x)*soft(f.pad.y-.97,.65);
        color=mix(color,brown.dark*.62,toe*min(1.,.31/aa)*.58*(1.-onHead)*(1.-onTail)*(1.-onEar));
    }
    float skin=onHead*(1.-onEar)*(1.-onNose)*(1.-onEye);
    if(skin>0.) {
        color=mix(color,lash*1.15,lashAt(q,au)*skin);
        float open=k.mood.x;
        if(q.x>(dog?62.:36.)) {
            float hollow=soft(f.mouth/UNIT-.45,au*.86+.61)*slope_(.03,.12,open)*skin;
            float top=lipLine(q.z,open),h=max(.01,(dog?21.5:17.)*open);
            vec2 t=vec2(q.z,q.y-lipLine(0.,open)+h*.948);
            float tongue=soft((length(t/vec2(dog?16.:9.,h*.594))-1.)*9.,au);
            vec3 inside=mix(vec3(0.20784,0.03529,0.02353),vec3(0.47059,0.09804,0.06275),slope_(0.,19.,top-q.y));
            vec3 lick=mix(vec3(0.61176,0.12941,0.14902),vec3(0.96078,0.45098,0.40784),slope_(.16,.91,1.-t.y/h));
            lick*=.72+.28*soft(length(t/vec2(17.,h*.57))-.63,.39);
            lick*=1.-.12*soft(abs(q.z)-.32,1.6)*slope_(.1,.4,t.y/h);
            vec3 mouth=mix(inside,lick,tongue);
            mouth*=.70+.30*slope_(-.8,3.,-f.mouth/UNIT);
            color=mix(color,mouth,hollow);
            float w=max(.7,.38*au);
            float a=abs(q.z),line;
            if(dog) {
                line=length(vec2(max(0.,a-20.),q.y-lipLine(min(a,20.),0.)));
                vec2 c=vec2(a-20.6,q.y-lipLine(20.6,open)),v=vec2(5.4,4.4);
                float crease=length(c-v*saturate(dot(c,v)/dot(v,v)));
                line=mix(line,crease,slope_(.02,.10,open));
                line=min(line,length(vec2(q.z,q.y-clamp(q.y,-36.,-19.)))+.9);
            } else {
                line=length(vec2(max(0.,a-23.),q.y-lipLine(min(a,23.),0.)));
                line=min(line,length(vec2(q.z,q.y-clamp(q.y,-28.5,-15.)))+.25);
            }
            float ink=soft(line-w,max(au*.9,.7))*min(1.,2.1/au);
            color=mix(color,vec3(0.46275,0.19216,0.13333),ink*(dog?.56:.68)*skin*(1.-hollow));
        }
    }
    if(onEye>0.) {
        float lid;
        vec3 glass=eyeColor(q,flat_,au,lid);
        float shade=mix(.81,1.,occlusion);
        Dye coat;if(dog)coat=brown;else coat=orange;
        vec3 cover=mix(mix(coat.dark,coat.mid,slope_(.1,.6,tone)),coat.lit,slope_(.55,1.,tone));
        color=mix(color,mix(glass*shade,cover,lid),onEye);
    }
    return saturate(color);
}
void main() {vec2 pixel=vec2(gl_FragCoord.x,tall-gl_FragCoord.y);
    float px=1.0/info.y;
    vec2 xy=vec2(pixel.x*px-info.z,info.w-pixel.y*px);
    float far=face.z,eye=face.w;
    vec3 view=vec3(face.y,0.,face.x),right=vec3(face.x,0.,-face.y);
    vec3 plane=right*xy.x+vec3(0.,xy.y,0.)+view*info.x;
    vec3 ray=normalize(view*(info.x+far)+vec3(0.,eye,0.)-plane);
    vec3 origin=plane-ray*info.x;
    float ground=0.;
    if(xy.y<7.) {
        float clear=1.;
        float ledge=-eye*info.x/far;
        for(int j=2;j<12;j+=3) {
            vec3 a=b[j].a.xyz;
            float deep=a.x*face.y+a.z*face.x;
            float zoom=far/(far+info.x-deep);
            vec2 s=xy-vec2(((a.x+.86)*face.x-a.z*face.y)*zoom,eye-(eye-ledge-.10)*zoom);
            float lift=max(0.,a.y-ledge-b[j].a.w);
            float contact=exp(-.085*s.x*s.x-2.2*s.y*s.y);
            clear*=1.-(.36+.48*contact)*contact/(1.+.76*lift);
        }
        vec3 mid=b[12].b.xyz;
        vec2 s=xy-vec2(mid.x*face.x-mid.z*face.y,-.3);
        float reach=mix(9.,.5*(b[13].b.x-b[12].a.x)+9.,abs(face.x));
        clear*=1.-.205*exp(-1.5*s.x*s.x/(reach*reach)-.19*s.y*s.y);
        ground=(1.-clear)*slope_(-8.8,-5.,xy.y);
    }
    ground*=1.-k.level.w; 
    vec4 result=vec4(vec3(0.16471,0.07843,0.07059)*ground,ground);
    float range=24.0+24.*abs(face.y);
    float z=range,last=99.,graze=99.,shelf=-99.;
    vec3 rim=vec3(0.),pos=vec3(0.);
    bool hit=false;
    float detail=plush?1.-slope_(.10,.30,px):0.,nap=max(1.4*px,.24*detail);
    for(int i=0;i<150;i++) {
        pos=origin+ray*z;
        float d=field(pos);
        if(d<.02){hit=true;break;}
        if(d>last && last<min(nap,graze) && (graze>9.||z>shelf-7.)) {
            graze=last;rim=pos+ray*max(last*.9,.07);
            if(shelf<-90.)shelf=z;
        }
        last=d;
        z-=max(d*.9,.07);
        if(z<-range)break;
    }
    if(graze<9.) {
        vec2 e=vec2(.5*px,-.5*px);
        vec3 s=vec3(0.);
        for(int i=0;i<4;i++) {
            vec3 o=i==0?e.xyy:i==1?e.yyx:i==2?e.yxy:e.xxx;
            s+=o*field(rim+o);
        }
        graze*=clamp(px*px/max(length(s),1e-4),.6,2.2);
    }
    float loose=0.;
    if(plush && graze<9.) {
        Field f=sampleAt(rim);
        float fur=min(min(f.trunk,f.tail),min(f.head,f.ear));
        vec3 q=faceSpace(rim);
        loose=.068*detail*pow(pile(q*1.7,vec3(0.)).w,1.4)*step(fur+.02,min(f.nose,f.tool))*step(.7,f.eye);
        if(!dog && f.tail<fur+.02)loose*=slope_(80.,96.,fromTip(rim));
        if(dog)loose*=slope_(2.,12.,cone0(q));
    }
    float over=soft(graze-.42*px-loose,px*.72+.035*detail*step(.001,loose));
    for(int i=0;i<2;i++) {
        if(i==0?!hit||over>=.98:over<=.004)continue;
        vec4 c=vec4(shadeAt(i==0?pos:rim,ray,px),1.);
        result=i==0?c:mix(result,c,over);
    }
    color_=result;
}
`;
