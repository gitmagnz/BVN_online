package net.play5d.game.bvn.rollback
{
   import flash.utils.getQualifiedClassName;
   import net.play5d.game.bvn.fighter.ctrler.FighterKeyCtrl;
   import net.play5d.game.bvn.fighter.vos.MoveTargetParamVO;
   import net.play5d.game.bvn.interfaces.IGameSprite;
   import flash.geom.Point;import flash.geom.Rectangle;import flash.geom.Matrix;import flash.geom.ColorTransform;
   import flash.geom.Matrix3D;import flash.geom.Vector3D;
   import flash.media.SoundTransform;
   public final class RollbackValues
   {
      // Pose capture owns these arrays already. Only exceptional scalars need encoding.
      public static function packNumbers(values:Array) : Array
      {
         for(var i:int=0;i<values.length;i++)
            if(!isFinite(values[i])) values[i]=pack(values[i]);
         return values;
      }
      public static function packExcept(data:Object,captured:Array) : Object
      {
         var result:Object={};
         for(var key:String in data) result[key]=captured.indexOf(key)>=0?data[key]:pack(data[key]);
         return result;
      }
      public static function unpackWithPose(data:Object) : Object
      {
         // RollbackPose resolves bindings and decodes its field values during restore.
         var result:Object={};
         for(var key:String in data)
            result[key]=key=="pose" || key=="rootHeader"?data[key]:unpack(data[key]);
         return result;
      }
      public static function pack(value:*) : *
      {
         if(value === undefined) return {"$number":"undefined"};
         if(value is Number)
         {
            if(isNaN(value)) return {"$number":"NaN"};
            if(!isFinite(value)) return {"$number":value>0?"+Infinity":"-Infinity"};
            return value;
         }
         if(value === null || value is String || value is Boolean) return value;
         if(value is Array)
         {
            var items:Array=[];
            for each(var item:* in value) items.push(pack(item));
            return items;
         }
         var kind:String=getQualifiedClassName(value);
         if(kind=="Object")
         {
            var result:Object={};
            for(var key:String in value)result[key]=pack(value[key]);
            return result;
         }
         if(value is Function){if(!RollbackContext.snapshotReferences)throw new Error("Function outside snapshot context");return {"$function":RollbackContext.snapshotReferences.functionRef(value as Function)};}
         if(value is Date)return {"$date":pack((value as Date).getTime())};
         if(value is FighterKeyCtrl){var inputRef:Object=RollbackContext.snapshotReferences?RollbackContext.snapshotReferences.binding(value):null;return inputRef?{"$inputReference":inputRef}:{"$keyController":pack(FighterKeyCtrl(value).captureRollbackKeyData())};}
         if(value is MoveTargetParamVO){
            var move:MoveTargetParamVO=MoveTargetParamVO(value);
            return {"$moveTarget":[pack(move.x),pack(move.y),move.followMcName,pack(move.target),pack(move.speed)]};
         }
         if(value is Point)return {"$point":packNumbers([value.x,value.y])};
         if(value is Rectangle){var rectId:String=RollbackContext.snapshotReferences?RollbackContext.snapshotReferences.rectangleRef(value):null;return rectId?{"$rectangleRef":rectId}:{"$rectangle":packNumbers([value.x,value.y,value.width,value.height])};}
         if(value is Matrix)return {"$matrix":packNumbers([value.a,value.b,value.c,value.d,value.tx,value.ty])};
         if(value is Matrix3D){
            var raw:Array=[];for each(var component:Number in Matrix3D(value).rawData)raw.push(component);
            return {"$matrix3D":packNumbers(raw)};
         }
         if(value is Vector3D)return {"$vector3D":packNumbers([value.x,value.y,value.z,value.w])};
         if(value is ColorTransform)return {"$color":packNumbers([value.redMultiplier,value.greenMultiplier,value.blueMultiplier,value.alphaMultiplier,value.redOffset,value.greenOffset,value.blueOffset,value.alphaOffset])};
         if(value is SoundTransform)return {"$soundTransform":packNumbers([value.volume,value.leftToLeft,value.leftToRight,value.rightToLeft,value.rightToRight])};
         var refs:RollbackCombatReferences=RollbackContext.snapshotReferences;
         var binding:Object=refs?refs.binding(value):null;
         if(binding)return {"$combatReference":binding};
         throw new Error("Unsupported snapshot value: "+kind);
      }
      public static function unpack(value:*) : *
      {
         if(value === null || typeof value != "object") return value;
         if(value is Array)
         {
            var items:Array=[];
            for(var index:String in value)items[index]=unpack(value[index]);
            return items;
         }
         if(getQualifiedClassName(value)!="Object")return value;
         if(value.hasOwnProperty("$function")){if(!RollbackContext.snapshotReferences)throw new Error("Missing function snapshot context");return RollbackContext.snapshotReferences.restoreFunction(value.$function);}
         if(value.hasOwnProperty("$date"))return new Date(unpack(value.$date));
         if(value.hasOwnProperty("$keyController")){var input:FighterKeyCtrl=new FighterKeyCtrl();input.restoreRollbackKeyData(value.$keyController);return input;}
         if(value.hasOwnProperty("$inputReference"))return RollbackContext.snapshotReferences.restoreBinding(value.$inputReference);
         if(value.hasOwnProperty("$moveTarget")){
            var parts:Array=value.$moveTarget,move:MoveTargetParamVO=new MoveTargetParamVO();
            move.x=unpack(parts[0]);move.y=unpack(parts[1]);move.followMcName=parts[2];
            move.target=unpack(parts[3]) as IGameSprite;move.speed=unpack(parts[4]) as Point;return move;
         }
         if(value.hasOwnProperty("$point")){var point:Array=unpack(value.$point);return new Point(point[0],point[1]);}
         if(value.hasOwnProperty("$rectangleRef"))return RollbackContext.snapshotReferences.restoreRectangle(value.$rectangleRef);
         if(value.hasOwnProperty("$rectangle")){var rect:Array=unpack(value.$rectangle);return new Rectangle(rect[0],rect[1],rect[2],rect[3]);}
         if(value.hasOwnProperty("$matrix")){var m:Array=unpack(value.$matrix);return new Matrix(m[0],m[1],m[2],m[3],m[4],m[5]);}
         if(value.hasOwnProperty("$matrix3D"))return new Matrix3D(Vector.<Number>(unpack(value.$matrix3D)));
         if(value.hasOwnProperty("$vector3D")){var vec:Array=unpack(value.$vector3D);return new Vector3D(vec[0],vec[1],vec[2],vec[3]);}
         if(value.hasOwnProperty("$combatReference"))return RollbackContext.snapshotReferences.restoreBinding(value.$combatReference);
         if(value.hasOwnProperty("$color")){var c:Array=unpack(value.$color);return new ColorTransform(c[0],c[1],c[2],c[3],c[4],c[5],c[6],c[7]);}
         if(value.hasOwnProperty("$soundTransform")){var audio:Array=unpack(value.$soundTransform),transform:SoundTransform=new SoundTransform(audio[0]);transform.leftToLeft=audio[1];transform.leftToRight=audio[2];transform.rightToLeft=audio[3];transform.rightToRight=audio[4];return transform;}
         if(value.hasOwnProperty("$number"))
         {
            if(value.$number == "NaN") return NaN;
            if(value.$number == "undefined") return undefined;
            if(value.$number == "+Infinity")return Number.POSITIVE_INFINITY;
            if(value.$number == "-Infinity")return Number.NEGATIVE_INFINITY;
            throw new Error("Unknown scalar encoding");
         }
         var result:Object={};
         for(var key:String in value) result[key] = unpack(value[key]);
         return result;
      }
   }
}
