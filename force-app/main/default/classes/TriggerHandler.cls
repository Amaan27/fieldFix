/** Base class for trigger handlers. Routes the trigger context to one overridable method. */
public virtual class TriggerHandler {
  private static Set<String> bypassed = new Set<String>();

  /** Switches a handler off for the rest of the transaction, for example during a data load. */
  public static void bypass(String handlerName) {
    bypassed.add(handlerName);
  }

  public static void clearBypass(String handlerName) {
    bypassed.remove(handlerName);
  }

  public void run() {
    if (bypassed.contains(String.valueOf(this).substringBefore(':'))) {
      return;
    }
    switch on Trigger.operationType {
      when BEFORE_INSERT {
        beforeInsert();
      }
      when BEFORE_UPDATE {
        beforeUpdate();
      }
      when AFTER_INSERT {
        afterInsert();
      }
      when AFTER_UPDATE {
        afterUpdate();
      }
      when AFTER_DELETE {
        afterDelete();
      }
      when AFTER_UNDELETE {
        afterUndelete();
      }
      when else {
        return;
      }
    }
  }

  protected virtual void beforeInsert() {
  }
  protected virtual void beforeUpdate() {
  }
  protected virtual void afterInsert() {
  }
  protected virtual void afterUpdate() {
  }
  protected virtual void afterDelete() {
  }
  protected virtual void afterUndelete() {
  }
}
