/// Signed distances for the articulated characters. Bodies are in Dock points.
/// Heads are modelled in the units of the turnaround sheet, about 280 tall.
extension Painter {
  static let form = #"""
    #include <metal_stdlib>
    using namespace metal;
    struct Bone { float4 a,b; };
    struct Ear { float4 root,axis,face,bend; };
    // Everything about the head arrives in skull space, ready to use.
    struct Skull {
        float4 forward,up,side;
        float4 mood;   // jaw, nap, joy, eraser pressure
        float4 lids;   // upper edge, lower edge, brow on each side
        float4 gaze;   // and how far the snout is flexed
        float4 level;  // up, square to the camera
        Ear ear[2];
    };
    // One pipeline per animal, so neither pays for the other.
    constant bool dog [[function_constant(0)]];
    constant bool plush [[function_constant(1)]];
    #define UNIT (dog?.139f:.135f)

    float join(float a,float b,float w) {
        float f=saturate(.5+.5*(b-a)/w);
        return mix(b,a,f)-w*f*(1-f);
    }
    float carve(float a,float b,float w) {return -join(-a,b,w);}
    float stroke(float3 p,float4 a,float4 b) {
        float3 v=b.xyz-a.xyz,q=p-a.xyz;
        float d=b.w-a.w,k=dot(v,v);
        float t=dot(q,v)/max(k,.001);
        float side=length(q-v*t);
        t=saturate(t+d*side*rsqrt(max(.001,k*(k-d*d))));
        return length(q-t*v)-mix(a.w,b.w,t);
    }
    float rod(float3 p,Bone b) {return stroke(p,b.a,b.b);}
    float egg(float3 p,float3 r) {
        float k=length(p/r);
        return k*(k-1)/max(length(p/(r*r)),1e-4);
    }
    float soft(float x,float w) {return 1-smoothstep(-w,w,x);}
    // Rounded scallops with a sharp cusp at every whole number.
    float scallop(float x) {float s=sin(3.14159*x);return sqrt(abs(s)+.0004);}

    float3 faceSpace(float3 p,constant Bone *b,constant Skull &k) {
        p-=b[15].a.xyz;
        float3 q=float3(dot(p,k.forward.xyz),dot(p,k.up.xyz),dot(p,k.side.xyz))/UNIT;
        // The snout flexes upward on its own, so a nose can reach the words
        // while the eyes stay level. It starts from the skull without a kink.
        float s=max(0.,q.x-(dog?40.:20.));
        q.y-=k.gaze.w*s*s*(dog?.5/90.:.5/70.);
        return q;
    }

    // The eyes are glass balls set into the skull, half turned to the side, so
    // they read from the front and in profile. Both share one mirrored socket.
    // RIM is the middle of the opening, on a gently flattened side of the face.
    #define RIM (dog?float3(63.5,5.4,34.6):float3(51.5,2.6,33.3))
    #define SOCKET (dog?float3(.924,.050,.379):float3(.896,.045,.442))
    #define BALL 44.4f
    #define SUNK (dog?39.4f:40.4f)
    #define EYE (RIM-SOCKET*SUNK)
    #define APERTURE (dog?17.5f:16.9f)
    // Across towards the ear, up, and the distance from the middle of the ball.
    float3 eyeSpace(float3 q) {
        float3 n=SOCKET;
        float3 v=float3(q.xy,abs(q.z))-EYE;
        float3 out=normalize(float3(-n.z,0,n.x));
        return float3(dot(v,out),dot(v,cross(out,n)),length(v));
    }
    // A wide almond. The lids meet in a soft corner, low on the outside.
    float eyeRound(float3 e) {
        // The lower lid hugs the cheek. The corners ease inward above it.
        float2 v=e.xy*float2(dog?.92:.86,1.);
        float x=v.x/APERTURE, t=max(x,0.);
        v.y+=(dog?2.1:4.2)*t*t;
        v.y*=1.+(dog?.07:.18)*x*x;
        v.y+=min(v.y,0.)*(dog?.06:.17);
        return length(v);
    }

    // The upper lip is the underside of the muzzle. Everything below hangs
    // from that one curve, so a smile always sits tucked beneath the snout.
    float lipLine(float z,float open) {
        float a=abs(z);
        if(dog)return mix(-41.,-37.4,open)+.010*z*z;
        return -31.2+(a<9.?.029:.030)*(a-9.)*(a-9.);
    }
    float mouthAt(float3 q,float open) {
        float w=dog?21.2:mix(11.,15.,open),h=max(.01,open)*(dog?21.5:17.);
        float top=lipLine(q.z,open);
        float2 v=float2(q.z,q.y-top);
        // A rounded scoop below the curved upper lip. Carry the low
        // corners up onto the cheeks with a continuous, soft cut.
        float2 oval=float2(v.x*(1.+.06*saturate(-v.y/h)),v.y);
        float bowl=(length(oval/float2(w,h))-1.)*min(w,h);
        return -join(-bowl,-v.y,2.2*saturate(open*4.));
    }

    // The shaved wood of the pencil is bare. Everything else is plush.
    float cone0(float3 q) {
        float3 c=q*float3(1,1,.76);
        return stroke(c,float4(50,-17,0,25.5),float4(119,-15,0,14.7));
    }

    struct Field {
        float trunk,leg,paw,tail,tool,head,eye,ear,nose,mouth;
        float along,span,rise;   // rubber axis, place along the back, height above it
        float3 pad;              // paw space
        int side;
    };
    void sculptHead(float3 q,constant Skull &k,thread Field &f) {
        float3 m=float3(q.xy,abs(q.z));
        float open=k.mood.x,d;
        float3 e=eyeSpace(q);
        float rr=eyeRound(e);
        float raise=q.z<0?k.lids.z:k.lids.w;
        // Flatten the skull around each eye, so the face tapers to the snout.
        float past=max(0.,e.x-17.);
        // The fox's two sides round into each other, so her brow has no crease.
        float3 facet=float3(q.xy,dog?m.z:sqrt(q.z*q.z+90.));
        float side=dot(facet-RIM,SOCKET)-(dog?2.0:1.8)-min((dog?.014:.007)*past*past,20.);
        if(dog) {
            d=egg(q-float3(-2,1,0),float3(74.29,70.5,74.97));
            d=carve(d,-side,9.);
            d=join(d,egg(q-float3(26.5,-30.9-2.*open,0),float3(61.03,41.31,55.88)),12.);
            d=join(d,egg(q-float3(71,-41.-2.*open,0),float3(30,18.4+4.2*open,32)),12.);
            // The pencil: a long smooth cone, a little fuller underneath.
            float3 c=q*float3(1,1,.74);
            float cone=stroke(c,float4(44,-15,0,19.5),float4(112,-13.4,0,11.8));
            cone=join(cone,egg(q-float3(91,-21.,0),float3(27,14.5,26.5)),10.);
            d=join(d,cone,15.);
        } else {
            // One volume. The skull runs down through broad temples into a
            // cheek that tapers to a soft point, with no waist beside the eye.
            d=egg(q-float3(-3,4,0),float3(67,61,69));
            d=join(d,stroke(m,float4(3,-10,0,53),float4(-7,-20,76,15)),22.);
            d=carve(d,-side,12.);
            // The jaw tucks up as she stretches her nose to the line.
            d=join(d,egg(q-float3(4,-27.5+14.*k.gaze.w,0),float3(50,36,78)),24.);
            // A small neat snout. The chin tucks in under the smile.
            float3 v=q*float3(1,1,.80);
            float snout=stroke(v,float4(38,-13,0,24.),float4(80,-15,0,11.8));
            snout=join(snout,egg(m-float3(69,-21.5,8.),float3(17.5,12.2,16.)),8.);
            snout=join(snout,egg(q-float3(37,-29,0),float3(38,19,35)),10.);
            d=join(d,snout,12.);
        }
        // A lid fold and a soft brow above each eye.
        if(rr<50.) {
            float above=smoothstep(-6.,12.,e.y);
            float fold=rr-APERTURE-4.8,brow=rr-APERTURE-13.-2.5*raise;
            // The brow ends above the eye. Meeting in the middle, two of them scowl.
            float apart=smoothstep(-15.,3.,e.x),aside=dog?1.:1.-.85*smoothstep(2.,24.,e.x);
            d-=above*aside*(1.6*exp(-fold*fold*.085)+(dog?2.7:2.6)*apart*exp(-brow*brow*.019));
        }
        f.mouth=mouthAt(q,open);
        float deep=dog?2.6:6.;
        if(open>.03 && q.x>(dog?52.:36.)) {
            float floor=-d-deep*smoothstep(.03,.4,open);
            d=carve(d,max(f.mouth,floor),1.7);
        }
        if(!dog) {
            // One thread of a smile, drawn from the nose down and around. On a
            // Dock pixel the ink alone is cleaner than ink and a groove.
            float a=abs(q.z);
            float line=length(float2(max(0.,a-23.),q.y-lipLine(min(a,23.),0.)));
            line=min(line,length(float2(q.z,q.y-clamp(q.y,-28.5,-17.))));
            if(plush)d+=1.05*exp(-line*line*.245)*step(30.,q.x);
        }
        // Set the glass a little below the rim.
        // The socket closes behind the lids, leaving one soft bump and a line.
        float shut=smoothstep(.55,1.,1.-(k.lids.x-k.lids.y)/2.5);
        d=carve(d,max(rr-APERTURE+.1,4.-dot(m-EYE,SOCKET))+34.*shut,2.2);
        d-=2.4*shut*exp(-rr*rr*.0045)*step(0.,q.x);
        f.head=d;
        f.eye=max(e.z-BALL,rr-APERTURE-.8)+9.*shut;
    }

    float3 earSpace(float3 q,constant Ear &e) {
        float3 v=q-e.root.xyz;
        float l=dot(v,e.axis.xyz),s=saturate(l/e.root.w);
        v-=e.bend.xyz*s*s;
        return float3(l,dot(v,cross(e.axis.xyz,e.face.xyz)),dot(v,e.face.xyz));
    }
    // An ear is fullest a third of the way up and tapers without a corner.
    float leaf(float x) {float w=saturate(1.-.82*(x-.42)*(x-.42));return 9.*w*w;}
    float earAt(float3 q,constant Ear &e) {
        float3 c=earSpace(q,e);
        float L=e.root.w;
        if(dog) {
            // A plump pendulous pillow, narrow where it hangs from.
            c.z+=.0035*c.y*c.y;
            float x=c.x/L-.52,w=saturate(1.-.9*x*x);
            return (stroke(c*float3(1,1,1.278),float4(0,0,0,20.55),float4(L,0,0,44.8))-7.*w*w)*.70;
        }
        // A thick rounded leaf with a wide hollow and a rolled rim.
        c.z+=.0042*c.y*c.y;
        float swell=leaf(c.x/L);
        float outer=(stroke(c*float3(1,1,1.7),float4(0,0,0,41.56),float4(L,0,0,15.5))-swell)*.60;
        if(outer>14.)return outer;
        float cup=stroke(float3(c.xy,(c.z-37.-14.*saturate(1.-.9*c.x/L))*1.25),float4(13,0,0,21.5),float4(L-8.,0,0,4.5))-swell;
        return carve(outer,cup*.74,4.);
    }

    float3 spine(float3 p,constant Bone *b,thread float3 &v,thread float &t) {
        float3 A=b[12].a.xyz,C=b[13].b.xyz,M=2*b[12].b.xyz-.5*(A+C);
        t=(p.x-A.x)/(C.x-A.x);
        float s=saturate(t),u=1-s;
        float3 c=A*u*u+M*2*u*s+C*s*s;
        v=p-c;
        return c;
    }
    Field sampleAt(float3 p,constant Bone *b,constant Skull &k) {
        Field f;
        // One continuous back through hips, middle and chest, wider than tall.
        float3 v;float t;
        spine(p,b,v,t);
        float s=saturate(t),u=1-s;
        float r=b[12].a.w*u*(1-2*s)+b[12].b.w*4*s*u+b[13].b.w*s*(2*s-1);
        float d=length(v*float3(1,1,dog?.88:.84))-r;
        f.span=t;f.rise=v.y/UNIT;
        d=join(d,rod(p,b[14]),2.8);
        f.leg=50;f.paw=50;f.pad=50;
        if(p.y<24) {
            for(int i=0;i<12;i+=3) {
                // A ray along the body must not step over a leg or the tail.
                float away=max(abs(p.x-b[i].a.x)-15.,abs(p.z-b[i].a.z)-11.);
                if(away>4.){f.leg=min(f.leg,away);continue;}
                float3 w=p-b[i+2].a.xyz,toe=b[i+2].b.xyz-b[i+2].a.xyz;
                // Turn the toes a little outwards, with the paw rolling
                // over the pad on each step.
                float spread=.37*sign(b[i+2].a.z);
                w.xz=float2(w.x*.929+spread*w.z,w.z*.929-spread*w.x);
                float2 dir=normalize(toe.xy);
                w=float3(dot(w.xy,dir),dot(w.xy,float2(-dir.y,dir.x)),w.z);
                float foot=egg(w-float3(.92,-.32,0),dog?float3(3.22,2.43,2.92):float3(3.06,2.41,2.72));
                foot=carve(foot,w.y+b[i+2].a.w,1.0);
                if(plush) {
                    float toes=abs(w.z)-(.68+.067*w.x);
                    foot+=.25*exp(-toes*toes*16.)*smoothstep(1.4,2.85,w.x);
                }
                float leg=join(rod(p,b[i]),rod(p,b[i+1]),1.35);
                leg=join(leg,foot,1.34);
                if(leg<f.leg)f.pad=w;
                f.leg=min(f.leg,leg);
                f.paw=min(f.paw,foot);
            }
        }
        f.trunk=join(d,f.leg,3.1);

        // Two fat capsules hold the whole tail. Step inside only when close.
        float4 root=b[16].a,bend=b[19].a,tip=b[22].b;
        root.w=bend.w=dog?8.2:9.6;tip.w=dog?8.2:6.;
        f.tail=min(stroke(p,root,bend),stroke(p,bend,tip));
        f.tool=50;f.along=0;
        if(f.tail<4.) {
            f.tail=40;
            for(int i=16;i<(dog?22:23);i++) {
                f.tail=join(f.tail,rod(p,b[i]),dog?1.4:(i>20?1.6:2.6));
            }
            if(dog) {
                float3 end=b[22].b.xyz,axis=normalize(end-b[20].b.xyz),q=p-end;
                // Square the tip against the baseline as the rubber presses down,
                // edge on to the camera so all of it touches the word.
                axis=normalize(mix(axis,k.level.xyz,k.mood.w));
                float l=dot(q,axis),s=length(q-axis*l),R=b[22].b.w;
                f.along=l;
                float dome=.010*s*s*(1.-k.mood.w),W=.5*(R+4.6);
                float2 c=float2(s-R+3.0+.07*max(0.,l),abs(l+W-R+dome)-W+3.0);
                float rubber=length(max(c,0.))+min(max(c.x,c.y),0.)-3.0;
                c=float2(abs(s-R+.6)-.85,abs(l+4.4)-1.42)+.45;
                float collar=length(max(c,0.))+min(max(c.x,c.y),0.)-.45;
                f.tool=min(rubber,collar);
            }
        }

        float3 q=faceSpace(p,b,k);
        float away=(length(q-(dog?float3(31,-6,0):float3(8,-4,0)))-(dog?122.:112.))*UNIT;
        f.head=away;f.eye=f.mouth=away+4.;
        // March against the rigid nose in world space. A bent snout shortens
        // the distance in skull space and can hide the very top of the nib.
        float3 button=p-b[15].b.xyz;
        f.nose=length(button)-1.74;
        if(f.nose<1.) {
            float3 v=float3(dot(button,k.forward.xyz),dot(button,k.up.xyz),dot(button,k.side.xyz))/UNIT;
            if(!dog)v.z*=1.+.030*max(0.,-v.y+3.);
            f.nose=egg(v,dog?float3(10.8,10.8,11.8):float3(8.2,8.8,12.8))*UNIT*.88;
        }
        // Wider than a pixel on any screen, or the bound shows up as a ring.
        if(away<3.) {
            sculptHead(q,k,f);
            f.head*=UNIT/(1.+.3*k.gaze.w);f.eye*=UNIT;f.mouth*=UNIT;
        }
        // Each ear answers with a simple bound until a ray comes close.
        float e[2];
        for(int i=0;i<2;i++) {
            constant Ear &ear=k.ear[i];
            float3 mid=ear.root.xyz+(ear.axis.xyz*ear.root.w+ear.bend.xyz)*(dog?.58:.32);
            e[i]=length(q-mid)-(dog?80.:78.);
            if(e[i]<22.)e[i]=earAt(q,ear);
        }
        f.ear=min(e[0],e[1])*UNIT;
        f.side=e[1]<e[0];
        return f;
    }
    // The large forms alone, for soft shadows and wide occlusion.
    float mass(float3 p,constant Bone *b,constant Skull &k) {
        float3 v;float t;
        spine(p,b,v,t);
        float d=length(v*float3(1,1,.82))-b[12].b.w;
        d=min(d,rod(p,b[14]));
        float3 q=faceSpace(p,b,k);
        float h=min(length(q)-(dog?74.:60.),egg(q-float3(dog?34:8,dog?-33:-20,0),dog?float3(65,42,62):float3(58,42,84)));
        h=min(h,stroke(q,float4(40,-15,0,24),float4(dog?131:84,-12,0,11)));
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
    float field(float3 p,constant Bone *b,constant Skull &k) {return shape(sampleAt(p,b,k));}
    """#
}
