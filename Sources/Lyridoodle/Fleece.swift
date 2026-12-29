extension Painter {
  static let fleece = #"""

    // A fixed scatter of hair follicles around each joint. Project the roots
    // onto the visible coat and comb them with the local surface direction.
    struct Hair {
        float4 pos [[position]];
        float4 color;
        float2 uv;
        float depth;
    };
    float random01(uint i) {
        i^=i>>16; i*=0x7feb352du; i^=i>>15; i*=0x846ca68bu; i^=i>>16;
        return float(i)*2.3283064e-10;
    }
    vertex Hair grow(uint i [[instance_id]],uint v [[vertex_id]],
                    constant float4 &info [[buffer(0)]],constant Bone *b [[buffer(1)]],
                    constant float4 &face [[buffer(2)]],
                    texture2d<float,access::read> base [[texture(0)]],
                    texture2d<float,access::read> surface [[texture(1)]]) {
        uint k=i*11;
        uint n=i%40;
        uint j=n<8 ? i%12 : n<18 ? 12+i%2 : n<26 ? 14 : n<29 ? 15 : n<36 ? 16+i%7 : 23+i%2;
        float4 joint=mix(b[j].a,b[j].b,j==14 ? 1.0 : random01(k+1));
        float2 pt=float2(joint.x*face.x-joint.z*face.y,joint.y);
        pt+=float2(random01(k+2)-.5,random01(k+3)-.5)*2.13*joint.w;
        float2 tex=(float2(info.z,info.w)+pt*float2(1,-1))*info.y;
        uint2 ix=uint2(max(tex,0.0));
        float4 data=surface.read(ix);
        Hair out={float4(-2,-2,0,1),float4(0),float2(0),0};
        if(data.w<0.39 || dot(data.xy,data.xy)<.01)return out;
        float t=float(v>>1), side=float(v&1)*2.-1.;
        float2 dir=normalize(data.xy);
        float2 crossDir=float2(-dir.y,dir.x);
        float len=mix(.31,1.15,random01(k+4));
        float spread=(random01(k+5)-.5)*.62;
        float width=(.072+.45/info.y)*(1.-.75*t);
        pt+=(data.xy*.56+crossDir*spread)*len*t+side*width*crossDir;
        float2 size=float2(base.get_width(),base.get_height())/info.y;
        out.pos=float4((pt+float2(info.z,-info.w))*2./size+float2(-1.,1.),0,1);
        float3 rgb=base.read(ix).rgb/max(.92,base.read(ix).a);
        float tint=random01(k+6);
        rgb*=.79+.38*tint;
        rgb+=.077*tint*tint;
        out.color=float4(rgb,.62*data.w);
        out.uv=float2(side,t);
        out.depth=data.z;
        return out;
    }
    fragment float4 fiber(Hair in [[stage_in]],texture2d<float,access::read> surface [[texture(0)]]) {
        float4 dest=surface.read(uint2(in.pos.xy));
        if(dest.z>in.depth+1.52 || (dest.w<.1 && abs(dest.z)>.01))discard_fragment();
        float alpha=in.color.a*(1.-in.uv.y*.47)*(1.-abs(in.uv.x)*.73);
        return float4(in.color.rgb*alpha,alpha);
    }
    """#
}
