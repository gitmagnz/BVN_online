package net.play5d.game.bvn.rollback
{
   import flash.utils.Dictionary;import flash.utils.describeType;
   // Resource closures are invoked with a restorable owner; captured activation variables remain explicit data.
   public final class RollbackCallable
   {
      private static var entries:Dictionary=new Dictionary(true);
      public static function make(fn:Function,owner:Object,activation:Object,code:String) : Function
      {
         var entry:Object={raw:fn,owner:owner,activation:activation,code:code};
         var wrapper:Function=function(... args):*{var target:Object=entry.resolver!=null?entry.resolver():entry.owner;return fn.apply(target,args);};entries[wrapper]=entry;return wrapper;
      }
      public static function info(fn:Function) : Object {return entries[fn];}
      public static function restore(fn:Function,resolve:Function) : Function
      {var entry:Object=entries[fn];if(!entry)throw new Error("Missing resource closure binding");entry.resolver=resolve;return fn;}
      public static function activation(value:Object) : Object
      {
         if(!value)return null;var names:Object={},out:Object={};for(var key:String in value)names[key]=true;
         for each(var field:XML in describeType(value).variable)names[String(field.@name)]=true;
         for(key in names)out[key]=value[key];return out;
      }
      public static function restoreActivation(value:Object,state:Object) : void {if(value && state)for(var key:String in state)value[key]=state[key];}
   }
}
