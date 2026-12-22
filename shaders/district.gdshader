shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://shaders/calm.gdshaderinc"
uniform vec3 field_pos = vec3(0.,-100.,0.);
uniform vec4 charge : source_color;
uniform float clock = 0.;
uniform int city_type = 0;
// Мир отвечает на игрока: волна от смены полюса, комбо и притяжение шара. alive = 0 — «Меньше движения».
uniform float flip_age = 9.;
uniform float combo = 0.;
uniform float alive = 1.;
uniform bool backdrop = true;   // false — арки ворот на трассе: они остаются яркими
varying vec3 pos;
varying float lamp;
varying float windows;
varying float plane;
varying float ripple;

void vertex(){
	float mode=UV2.x;
	float t=clock;
	float phase=MODEL_MATRIX[3].y+UV.y;
	lamp=UV2.y;
	windows=0.;
	if(mode==1. || mode==7.){
		float a=t*(mode==1.?1.:-1.)*(city_type==4?2.3:0.54);
		mat2 m=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
		VERTEX.xy=UV+m*(VERTEX.xy-UV);
		NORMAL.xy=m*NORMAL.xy;
	}else if(mode==2.){
		VERTEX.z+=0.34*sin(phase+t*1.72);
		VERTEX.y+=0.13*cos(t+phase);
	}else if(mode==3.){
		lamp*=0.73+0.27*sin(5.*t+phase);
		if(city_type==2){VERTEX.z+=0.12*sin(phase+t*4.);}
	}else if(mode==4.){
		VERTEX.y+=mod(t*4.5*sign(VERTEX.x)+phase*0.34,14.)-7.;
	}else if(mode==5.){
		VERTEX.z+=0.55*sin(phase+t*3.1);
	}else if(mode==6.){
		float k=fract(floor((VERTEX.z+0.02)*4.)*0.2+t*0.72+MODEL_MATRIX[3].y*0.21);
		VERTEX.xy=UV+(VERTEX.xy-UV)*max(0.001,sin(k*3.14159));
		VERTEX.z=0.1+k*1.95;
		VERTEX.x+=0.23*sin(k*5.);
	}else if(mode==8.){windows=1.;}
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	plane=abs(NORMAL.y);
	float power=max(0.,1.-abs(field_pos.y-pos.y)*0.42);
	float side=smoothstep(-2.,2.,field_pos.x*sign(pos.x));
	float wave=power*side;
	if(city_type==2 && mode==3.){VERTEX.z+=wave*0.43;}
	float away=abs(field_pos.y-pos.y);
	float front=away-flip_age*20.;
	ripple=backdrop?exp(-front*front*0.12)*exp(-flip_age*1.5)*alive:0.;
	if(backdrop && mode>0.5){
		if(city_type==1 && (mode==2.||mode==5.)){      // кристаллы отклоняются от шара
			VERTEX.x+=sign(pos.x)*(power*0.42+ripple*0.3)*alive;
		}else if(city_type==2 && (mode==3.||mode==5.)){ // панели комикса подпрыгивают с комбо и кренятся к шару
			VERTEX.z+=combo*alive*0.30*abs(sin(t*6.+phase));
			VERTEX.x-=sign(pos.x)*wave*alive*0.12*VERTEX.z;
		}else if(city_type==4 && mode==6.){             // стружка тянется к стене, у которой шар
			VERTEX.x-=sign(pos.x)*wave*alive*0.4;
		}
	}
	float diffuse=max(0.,dot(NORMAL,normalize(vec3(-0.38,-0.55,0.77))));
	float k=city_type==2 ? 0.46+step(0.5,diffuse)*0.35 : 0.29+0.64*diffuse;
	float gleam=0.5+0.5*sin(pos.x*3.3+pos.y*1.6+t*0.7);
	if(city_type==3 || city_type==4){k+=0.4*pow(gleam,6.)*diffuse;}
	COLOR.rgb=COLOR.rgb*(k+lamp*0.67)+charge.rgb*(wave*(0.08+lamp*0.25)+ripple*(0.10+lamp*0.35));
}
void fragment(){
	vec3 col=COLOR.rgb;
	if(windows>0.5){
		vec2 grid=vec2((plane>0.5?pos.x:pos.y)*4.5,pos.z*3.8);
		vec2 cell=fract(grid);
		float lit=step(0.37,fract(dot(floor(grid),vec2(0.618,0.37))+0.13*sin(clock)));
		col+=vec3(0.12,0.39,0.78)*lit*step(0.3,cell.x)*step(0.5,cell.y);
		col+=charge.rgb*ripple*0.9*step(0.3,cell.x)*step(0.5,cell.y);   // окна загораются цветом полюса
	}
	col*=mix(0.38,0.81,smoothstep(-5.,1.,pos.z));
	ALBEDO=backdrop?calm(col,city_type,1.0):col;
}
