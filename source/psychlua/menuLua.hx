package psychlua;

import Type.ValueType;
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import openfl.filters.ShaderFilter;

#if SHADERS_ALLOWED
import flixel.addons.display.FlxRuntimeShader;
import backend.utils.ShaderUtil;
#end

#if LUA_ALLOWED
typedef MenuLuaState = cpp.RawPointer<Lua_State>;
#end

class MenuLua
{
	#if LUA_ALLOWED
	public var lua:MenuLuaState = null;
	#end
	public var scriptName:String = '';
	public var closed:Bool = false;

	public var sprites:Map<String, FlxSprite> = new Map();
	public var texts:Map<String, FlxText> = new Map();
	public var tweens:Map<String, FlxTween> = new Map();
	public var cameras:Map<String, FlxCamera> = new Map();

	#if SHADERS_ALLOWED
	public var shaders:Map<String, FlxRuntimeShader> = new Map();
	#end

	public var hasUpdate:Bool = false;
	public var hasAction:Bool = false;
	public var blockVanillaInput:Bool = false;

	private var _missingCalls:Map<String, Bool> = new Map();

	public function new(scriptName:String, stateTag:String)
	{
		#if LUA_ALLOWED
		if (!sys.FileSystem.exists(scriptName)) return;

		lua = LuaL.newstate();
		LuaL.openlibs(lua);
		this.scriptName = scriptName;

		var rawCode:String = sys.io.File.getContent(scriptName);
		var processedCode:String = preprocessCode(rawCode);

		hasUpdate = processedCode.indexOf('function __fdc_update') != -1;
		hasAction = processedCode.indexOf('function __fdc_action') != -1;

		try
		{
			var result:Int = LuaL.dostring(lua, processedCode);
			var resultStr:String = Lua.tostring(lua, result);
			if (resultStr != null && result != 0)
			{
				lime.app.Application.current.window.alert(resultStr, 'Error on MenuLua script!');
				lua = null;
				return;
			}
		}
		catch (e:Dynamic)
		{
			trace(e);
			return;
		}

		set('freeplay', stateTag == 'freeplay');
		set('mainMenu', stateTag == 'mainMenu');
		set('storyMenu', stateTag == 'storyMenu');
		set('titleScreen', stateTag == 'titleScreen');
		set('screenWidth', FlxG.width);
		set('screenHeight', FlxG.height);
		set('elapsed', 0.0);
		set('curBeat', 0);
		set('actionType', '');
		set('actionValue', '');
		set('version', MainMenuState.psychEngineVersion.trim());
		set('jsVersion', MainMenuState.psychEngineJSVersion.trim());

		registerCallbacks();
		#end
	}

	private function preprocessCode(code:String):String
	{
		var res:String = code;
		res = ~/function\s+foraDosChart\s*\(\s*create\s*\)/g.replace(res, 'function __fdc_create()');
		res = ~/function\s+foraDosChart\s*\(\s*createPost\s*\)/g.replace(res, 'function __fdc_createPost()');
		res = ~/function\s+foraDosChart\s*\(\s*update\s*\)/g.replace(res, 'function __fdc_update()');
		res = ~/function\s+foraDosChart\s*\(\s*beatHit\s*\)/g.replace(res, 'function __fdc_beatHit()');
		res = ~/function\s+foraDosChart\s*\(\s*action\s*\)/g.replace(res, 'function __fdc_action()');
		res = ~/function\s+foraDosChart\s*\(\s*\)/g.replace(res, 'function __fdc_action()');
		return res;
	}

	private function registerCallbacks():Void
	{
		set('makeLuaSprite', function(tag:String, ?image:String = null, ?x:Float = 0, ?y:Float = 0)
		{
			removeObject(tag);
			var spr:FlxSprite = new FlxSprite(x, y);
			if (image != null && image.length > 0)
			{
				spr.loadGraphic(Paths.image(image));
			}
			spr.antialiasing = ClientPrefs.globalAntialiasing;
			sprites.set(tag, spr);
		});

		set('makeGraphic', function(tag:String, width:Int, height:Int, color:String)
		{
			var spr:FlxSprite = sprites.get(tag);
			if (spr != null)
			{
				spr.makeGraphic(width, height, CoolUtil.colorFromString(color));
			}
		});

		set('loadGraphic', function(tag:String, image:String)
		{
			var spr:FlxSprite = sprites.get(tag);
			if (spr != null && image != null && image.length > 0)
			{
				spr.loadGraphic(Paths.image(image));
			}
		});

		set('makeAnimatedLuaSprite', function(tag:String, ?image:String = null, ?x:Float = 0, ?y:Float = 0, ?spriteType:String = 'sparrow')
		{
			removeObject(tag);
			var spr:FlxSprite = new FlxSprite(x, y);
			if (image != null && image.length > 0)
			{
				spr.frames = Paths.getSparrowAtlas(image);
			}
			spr.antialiasing = ClientPrefs.globalAntialiasing;
			sprites.set(tag, spr);
		});

		set('addAnimationByPrefix', function(tag:String, name:String, prefix:String, framerate:Int = 24, loop:Bool = true)
		{
			var spr:FlxSprite = sprites.get(tag);
			if (spr != null)
			{
				spr.animation.addByPrefix(name, prefix, framerate, loop);
				if (spr.animation.curAnim == null) spr.animation.play(name, true);
			}
		});

		set('playAnim', function(tag:String, name:String, ?forced:Bool = false, ?reverse:Bool = false, ?startFrame:Int = 0)
		{
			var spr:FlxSprite = sprites.get(tag);
			if (spr != null)
			{
				spr.animation.play(name, forced, reverse, startFrame);
			}
		});

		set('addLuaSprite', function(tag:String, ?front:Bool = false)
		{
			var spr:FlxSprite = sprites.get(tag);
			if (spr != null && FlxG.state != null)
			{
				if (front) FlxG.state.add(spr);
				else FlxG.state.insert(0, spr);
			}
		});

		set('removeLuaSprite', function(tag:String, ?destroy:Bool = true)
		{
			removeObject(tag, destroy);
		});

		set('makeLuaText', function(tag:String, text:String, width:Int, x:Float, y:Float)
		{
			removeObject(tag);
			var txt:FlxText = new FlxText(x, y, width, text, 16);
			txt.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			txt.antialiasing = ClientPrefs.globalAntialiasing;
			texts.set(tag, txt);
		});

		set('addLuaText', function(tag:String)
		{
			var txt:FlxText = texts.get(tag);
			if (txt != null && FlxG.state != null)
			{
				FlxG.state.add(txt);
			}
		});

		set('removeLuaText', function(tag:String, ?destroy:Bool = true)
		{
			removeObject(tag, destroy);
		});

		set('setTextString', function(tag:String, text:String)
		{
			var txt:FlxText = texts.get(tag);
			if (txt != null) txt.text = text;
		});

		set('setTextSize', function(tag:String, size:Int)
		{
			var txt:FlxText = texts.get(tag);
			if (txt != null) txt.size = size;
		});

		set('setTextColor', function(tag:String, color:String)
		{
			var txt:FlxText = texts.get(tag);
			if (txt != null) txt.color = CoolUtil.colorFromString(color);
		});

		set('setTextFont', function(tag:String, font:String)
		{
			var txt:FlxText = texts.get(tag);
			if (txt != null) txt.font = Paths.font(font);
		});

		set('setTextAlignment', function(tag:String, alignment:String)
		{
			var txt:FlxText = texts.get(tag);
			if (txt != null)
			{
				switch (alignment.toLowerCase())
				{
					case 'right': txt.alignment = RIGHT;
					case 'center': txt.alignment = CENTER;
					default: txt.alignment = LEFT;
				}
			}
		});

		set('screenCenter', function(tag:String, ?pos:String = 'xy')
		{
			var obj:FlxObject = getObj(tag);
			if (obj != null)
			{
				switch (pos.toLowerCase())
				{
					case 'x': obj.screenCenter(X);
					case 'y': obj.screenCenter(Y);
					default: obj.screenCenter(XY);
				}
			}
		});

		set('scaleObject', function(tag:String, x:Float, y:Float, ?updateHitbox:Bool = true)
		{
			var spr:FlxSprite = sprites.get(tag);
			if (spr != null)
			{
				spr.scale.set(x, y);
				if (updateHitbox) spr.updateHitbox();
			}
		});

		set('updateHitbox', function(tag:String)
		{
			var spr:FlxSprite = sprites.get(tag);
			if (spr != null) spr.updateHitbox();
		});

		set('setProperty', function(variable:String, value:Dynamic)
		{
			var split:Array<String> = variable.split('.');
			if (split.length == 1)
			{
				if (FlxG.state != null) Reflect.setProperty(FlxG.state, variable, value);
				return;
			}
			var target:Dynamic = resolveTarget(split[0]);
			if (target == null) return;
			for (i in 1...split.length - 1)
			{
				target = Reflect.getProperty(target, split[i]);
				if (target == null) return;
			}
			Reflect.setProperty(target, split[split.length - 1], value);
		});

		set('getProperty', function(variable:String):Dynamic
		{
			var split:Array<String> = variable.split('.');
			if (split.length == 1)
			{
				return FlxG.state != null ? Reflect.getProperty(FlxG.state, variable) : null;
			}
			var target:Dynamic = resolveTarget(split[0]);
			if (target == null) return null;
			for (i in 1...split.length - 1)
			{
				target = Reflect.getProperty(target, split[i]);
				if (target == null) return null;
			}
			return Reflect.getProperty(target, split[split.length - 1]);
		});

		set('makeLuaCamera', function(tag:String, ?bgColor:String = '0x00000000')
		{
			var cam:FlxCamera = new FlxCamera();
			cam.bgColor = CoolUtil.colorFromString(bgColor);
			FlxG.cameras.add(cam, false);
			cameras.set(tag, cam);
		});

		set('setObjectCamera', function(tag:String, camName:String)
		{
			var obj:FlxBasic = getObj(tag);
			if (obj == null) return;
			var cam:FlxCamera = cameras.get(camName);
			if (cam == null && (camName == 'camGame' || camName == 'default')) cam = FlxG.camera;
			if (cam != null) obj.cameras = [cam];
		});

		set('setMenuZoom', function(zoom:Float, ?camName:String = 'camGame')
		{
			var cam:FlxCamera = (camName == 'camGame' || camName == 'default') ? FlxG.camera : cameras.get(camName);
			if (cam != null) cam.zoom = zoom;
		});

		set('doTweenX', function(tag:String, vars:String, value:Dynamic, duration:Float, ?ease:String = 'linear')
		{
			startTween(tag, vars, {x: value}, duration, ease);
		});

		set('doTweenY', function(tag:String, vars:String, value:Dynamic, duration:Float, ?ease:String = 'linear')
		{
			startTween(tag, vars, {y: value}, duration, ease);
		});

		set('doTweenAlpha', function(tag:String, vars:String, value:Dynamic, duration:Float, ?ease:String = 'linear')
		{
			startTween(tag, vars, {alpha: value}, duration, ease);
		});

		set('doTweenAngle', function(tag:String, vars:String, value:Dynamic, duration:Float, ?ease:String = 'linear')
		{
			startTween(tag, vars, {angle: value}, duration, ease);
		});

		set('doTweenZoom', function(tag:String, camName:String, value:Float, duration:Float, ?ease:String = 'linear')
		{
			var cam:FlxCamera = (camName == 'camGame' || camName == 'default') ? FlxG.camera : cameras.get(camName);
			if (cam != null)
			{
				cancelTween(tag);
				tweens.set(tag, FlxTween.tween(cam, {zoom: value}, duration, {ease: getEase(ease)}));
			}
		});

		set('cancelTween', function(tag:String)
		{
			cancelTween(tag);
		});

		#if SHADERS_ALLOWED
		set('initLuaShader', function(name:String)
		{
			if (!ClientPrefs.shaders) return false;
			if (shaders.exists(name)) return true;
			var sh:FlxRuntimeShader = ShaderUtil.createRuntimeShader(name);
			if (sh != null)
			{
				shaders.set(name, sh);
				return true;
			}
			return false;
		});

		set('setSpriteShader', function(tag:String, shaderName:String)
		{
			if (!ClientPrefs.shaders) return;
			var spr:FlxSprite = sprites.get(tag);
			if (spr != null && shaders.exists(shaderName))
			{
				spr.shader = shaders.get(shaderName);
			}
		});

		set('setCameraShader', function(camName:String, shaderName:String)
		{
			if (!ClientPrefs.shaders) return;
			var cam:FlxCamera = (camName == 'camGame' || camName == 'default') ? FlxG.camera : cameras.get(camName);
			if (cam != null && shaders.exists(shaderName))
			{
				cam.setFilters([new ShaderFilter(shaders.get(shaderName))]);
			}
		});

		set('setShaderFloat', function(tag:String, prop:String, value:Float)
		{
			var sh:FlxRuntimeShader = getShaderTarget(tag);
			if (sh != null) sh.setFloat(prop, value);
		});

		set('setShaderInt', function(tag:String, prop:String, value:Int)
		{
			var sh:FlxRuntimeShader = getShaderTarget(tag);
			if (sh != null) sh.setInt(prop, value);
		});

		set('setShaderBool', function(tag:String, prop:String, value:Bool)
		{
			var sh:FlxRuntimeShader = getShaderTarget(tag);
			if (sh != null) sh.setBool(prop, value);
		});
		#end

		set('playSound', function(sound:String, ?volume:Float = 1)
		{
			FlxG.sound.play(Paths.sound(sound), volume);
		});

		set('playMusic', function(sound:String, ?volume:Float = 1, ?loop:Bool = true)
		{
			FlxG.sound.playMusic(Paths.music(sound), volume, loop);
		});

		set('keyJustPressed', function(name:String):Bool
		{
			return switch (name.toLowerCase())
			{
				case 'left': PlayerSettings.player1.controls.UI_LEFT_P;
				case 'down': PlayerSettings.player1.controls.UI_DOWN_P;
				case 'up': PlayerSettings.player1.controls.UI_UP_P;
				case 'right': PlayerSettings.player1.controls.UI_RIGHT_P;
				case 'accept': PlayerSettings.player1.controls.ACCEPT;
				case 'back': PlayerSettings.player1.controls.BACK;
				case 'space': FlxG.keys.justPressed.SPACE;
				default: false;
			};
		});

		set('keyPressed', function(name:String):Bool
		{
			return switch (name.toLowerCase())
			{
				case 'left': PlayerSettings.player1.controls.UI_LEFT;
				case 'down': PlayerSettings.player1.controls.UI_DOWN;
				case 'up': PlayerSettings.player1.controls.UI_UP;
				case 'right': PlayerSettings.player1.controls.UI_RIGHT;
				default: false;
			};
		});

		set('mouseClicked', function(?button:String = 'left'):Bool
		{
			return switch (button.toLowerCase())
			{
				case 'right': FlxG.mouse.justPressedRight;
				case 'middle': FlxG.mouse.justPressedMiddle;
				default: FlxG.mouse.justPressed;
			};
		});

		set('getMouseX', function():Float return FlxG.mouse.screenX);
		set('getMouseY', function():Float return FlxG.mouse.screenY);

		set('setBlockVanillaInput', function(block:Bool)
		{
			blockVanillaInput = block;
		});

		set('runAction', function(value:String)
		{
			triggerAction('custom', value);
		});

		set('getSongScore', function(song:String, diff:Int):Int
		{
			return Highscore.getScore(song, diff);
		});

		set('getSongRating', function(song:String, diff:Int):Float
		{
			return Highscore.getRating(song, diff);
		});

		set('loadSong', function(name:String, ?difficultyNum:Int = 1)
		{
			var songLowercase:String = Paths.formatToSongPath(name);
			var poop:String = Highscore.formatSong(songLowercase, difficultyNum);
			PlayState.SONG = Song.loadFromJson(poop, songLowercase);
			PlayState.isStoryMode = false;
			PlayState.storyDifficulty = difficultyNum;
			LoadingState.loadAndSwitchState(new PlayState());
		});

		set('switchState', function(stateName:String)
		{
			switch (stateName.toLowerCase())
			{
				case 'mainmenu': FlxG.switchState(MainMenuState.new);
				case 'freeplay': FlxG.switchState(FreeplayState.new);
				case 'storymenu': FlxG.switchState(StoryMenuState.new);
				case 'title': FlxG.switchState(TitleState.new);
			}
		});
	}
	private function resolveTarget(name:String):Dynamic
	{
		if (name == 'camGame' || name == 'default') return FlxG.camera;
		if (cameras.exists(name)) return cameras.get(name);
		if (sprites.exists(name)) return sprites.get(name);
		if (texts.exists(name)) return texts.get(name);
		if (FlxG.state != null) return Reflect.getProperty(FlxG.state, name);
		return null;
	}

	private function getObj(tag:String):Dynamic
	{
		if (sprites.exists(tag)) return sprites.get(tag);
		if (texts.exists(tag)) return texts.get(tag);
		return null;
	}

	#if SHADERS_ALLOWED
	private function getShaderTarget(tag:String):FlxRuntimeShader
	{
		if (shaders.exists(tag)) return shaders.get(tag);
		var spr:FlxSprite = sprites.get(tag);
		if (spr != null && Std.isOfType(spr.shader, FlxRuntimeShader)) return cast spr.shader;
		return null;
	}
	#end

	private function removeObject(tag:String, destroy:Bool = true):Void
	{
		var spr:FlxSprite = sprites.get(tag);
		if (spr != null)
		{
			if (FlxG.state != null) FlxG.state.remove(spr, true);
			if (destroy) spr.destroy();
			sprites.remove(tag);
		}
		var txt:FlxText = texts.get(tag);
		if (txt != null)
		{
			if (FlxG.state != null) FlxG.state.remove(txt, true);
			if (destroy) txt.destroy();
			texts.remove(tag);
		}
	}

	private function startTween(tag:String, vars:String, values:Dynamic, duration:Float, ease:String):Void
	{
		var target:Dynamic = resolveTarget(vars);
		if (target == null) return;
		cancelTween(tag);
		tweens.set(tag, FlxTween.tween(target, values, duration, {ease: getEase(ease)}));
	}

	private function cancelTween(tag:String):Void
	{
		var tw:FlxTween = tweens.get(tag);
		if (tw != null)
		{
			tw.cancel();
			tweens.remove(tag);
		}
	}

	private function getEase(ease:String):EaseFunction
	{
		return switch (ease.toLowerCase())
		{
			case 'quadin': FlxEase.quadIn;
			case 'quadout': FlxEase.quadOut;
			case 'quadinout': FlxEase.quadInOut;
			case 'cubein': FlxEase.cubeIn;
			case 'cubeout': FlxEase.cubeOut;
			case 'cubeinout': FlxEase.cubeInOut;
			case 'quartin': FlxEase.quartIn;
			case 'quartout': FlxEase.quartOut;
			case 'quartinout': FlxEase.quartInOut;
			case 'quintin': FlxEase.quintIn;
			case 'quintout': FlxEase.quintOut;
			case 'quintinout': FlxEase.quintInOut;
			case 'sinein': FlxEase.sineIn;
			case 'sineout': FlxEase.sineOut;
			case 'sineinout': FlxEase.sineInOut;
			case 'bouncein': FlxEase.bounceIn;
			case 'bounceout': FlxEase.bounceOut;
			case 'elasticin': FlxEase.elasticIn;
			case 'elasticout': FlxEase.elasticOut;
			case 'backin': FlxEase.backIn;
			case 'backout': FlxEase.backOut;
			case 'backinout': FlxEase.backInOut;
			default: FlxEase.linear;
		};
	}

	public function updateStep(elapsed:Float):Void
	{
		#if LUA_ALLOWED
		if (lua == null || closed) return;

		if (hasUpdate)
		{
			set('elapsed', elapsed);
			call('__fdc_update');
		}

		if (hasAction)
		{
			var ctrl = PlayerSettings.player1.controls;
			if (ctrl.UI_UP_P) triggerAction('key', 'up');
			if (ctrl.UI_DOWN_P) triggerAction('key', 'down');
			if (ctrl.UI_LEFT_P) triggerAction('key', 'left');
			if (ctrl.UI_RIGHT_P) triggerAction('key', 'right');
			if (ctrl.ACCEPT) triggerAction('key', 'accept');
			if (ctrl.BACK) triggerAction('key', 'back');
			if (FlxG.keys.justPressed.SPACE) triggerAction('key', 'space');
			if (FlxG.mouse.justPressed) triggerAction('mouse', 'left');
			if (FlxG.mouse.justPressedRight) triggerAction('mouse', 'right');
			if (FlxG.mouse.wheel > 0) triggerAction('scroll', 'up');
			if (FlxG.mouse.wheel < 0) triggerAction('scroll', 'down');
		}
		#end
	}

	public function triggerAction(type:String, value:String):Void
	{
		#if LUA_ALLOWED
		if (lua == null || closed || !hasAction) return;
		set('actionType', type);
		set('actionValue', value);
		call('__fdc_action');
		#end
	}

	public function beatHitStep(curBeat:Int):Void
	{
		#if LUA_ALLOWED
		if (lua == null || closed) return;
		set('curBeat', curBeat);
		call('__fdc_beatHit');
		#end
	}

	public function call(func:String, ?args:Array<Dynamic>):Dynamic
	{
		#if LUA_ALLOWED
		if (lua == null || closed || _missingCalls.exists(func)) return null;

		Lua.getglobal(lua, func);
		var type:Int = Lua.type(lua, -1);
		if (type != Lua.TFUNCTION)
		{
			Lua.pop(lua, 1);
			_missingCalls.set(func, true);
			return null;
		}

		if (args != null)
		{
			for (arg in args) Convert.toLua(lua, arg);
		}

		var status:Int = Lua.pcall(lua, args != null ? args.length : 0, 1, 0);
		if (status != 0)
		{
			var err:String = Lua.tostring(lua, -1);
			Lua.pop(lua, 1);
			lime.app.Application.current.window.alert(err, 'MenuLua Error ($func)');
			return null;
		}

		var ret:Dynamic = Convert.fromLua(lua, -1);
		Lua.pop(lua, 1);
		return ret;
		#else
		return null;
		#end
	}

	public function set(variable:String, data:Dynamic):Void
	{
		#if LUA_ALLOWED
		if (lua == null) return;

		if (Reflect.isFunction(data))
		{
			_missingCalls.remove(variable);
			Convert.addCallback(lua, variable, data);
			return;
		}

		_missingCalls.remove(variable);
		Convert.toLua(lua, data);
		Lua.setglobal(lua, variable);
		#end
	}

	public function stop():Void
	{
		#if LUA_ALLOWED
		closed = true;
		if (lua == null) return;
		Convert.releaseState(lua);
		Lua.close(lua);
		sprites.clear();
		texts.clear();
		tweens.clear();
		cameras.clear();
		#if SHADERS_ALLOWED
		shaders.clear();
		#end
		lua = null;
		#end
	}

	public static function loadMenuScripts(stateTag:String):Array<MenuLua>
	{
		var list:Array<MenuLua> = [];
		#if (MODS_ALLOWED && LUA_ALLOWED)
		var folders:Array<String> = [Paths.mods('scripts/menus/')];
		if (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
		{
			folders.push(Paths.mods(Mods.currentModDirectory + '/scripts/menus/'));
		}
		for (folder in folders)
		{
			if (sys.FileSystem.exists(folder) && sys.FileSystem.isDirectory(folder))
			{
				for (file in sys.FileSystem.readDirectory(folder))
				{
					if (file.endsWith('.lua'))
					{
						var script = new MenuLua(folder + file, stateTag);
						if (script.lua != null) list.push(script);
					}
				}
			}
		}
		#end
		return list;
	}
}
