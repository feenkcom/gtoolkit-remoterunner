"
I am emitted by a {{gtClass:GtRrMutexWatchdog}} when an acquisition of its monitor has been held for its maximum hold or longer, and again, with the next `reportNumber`, each time it is held for another multiple of it.
I carry the acquisitionCount, how long it had been held, the owner process's name and priority, how many processes were waiting (advisory), and the owner's call stack as a string (in the JSON log and the Owner stack view, not in the one-line form).
"
Class {
	#name : #GtRrMutexHeldTooLongSignal,
	#superclass : #GtRrMutexWatchdogSignal,
	#instVars : [
		'acquisitionCount',
		'heldMilliseconds',
		'reportNumber',
		'ownerName',
		'ownerPriority',
		'waitingCount',
		'ownerStack'
	],
	#category : #'RemoteRunner-Signals'
}

{ #category : #'instance creation' }
GtRrMutexHeldTooLongSignal class >> fromGtJsonDictionary: aDictionary [
	| signal |
	signal := super fromGtJsonDictionary: aDictionary.
	aDictionary
		at: 'acquisitionCount'
			ifPresent: [ :aValue | signal acquisitionCount: aValue ];
		at: 'heldMilliseconds'
			ifPresent: [ :aValue | signal heldMilliseconds: aValue ];
		at: 'reportNumber' ifPresent: [ :aValue | signal reportNumber: aValue ];
		at: 'ownerName' ifPresent: [ :aValue | signal ownerName: aValue ];
		at: 'ownerPriority' ifPresent: [ :aValue | signal ownerPriority: aValue ];
		at: 'waitingCount' ifPresent: [ :aValue | signal waitingCount: aValue ];
		at: 'ownerStack' ifPresent: [ :aValue | signal ownerStack: aValue ].
	^ signal
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> acquisitionCount [
	"Answer the acquisitionCount of the acquisition held too long"

	^ acquisitionCount
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> acquisitionCount: anInteger [
	acquisitionCount := anInteger
]

{ #category : #converting }
GtRrMutexHeldTooLongSignal >> asGtJsonLogDictionary [
	^ super asGtJsonLogDictionary
		at: 'acquisitionCount' put: acquisitionCount;
		at: 'heldMilliseconds' put: heldMilliseconds;
		at: 'reportNumber' put: reportNumber;
		at: 'ownerName' put: ownerName;
		at: 'ownerPriority' put: ownerPriority;
		at: 'waitingCount' put: waitingCount;
		at: 'ownerStack' put: ownerStack;
		yourself
]

{ #category : #ui }
GtRrMutexHeldTooLongSignal >> gtOwnerStackFor: aView [
	<gtView>
	ownerStack ifNil: [ ^ aView empty ].
	^ aView textEditor
		title: 'Owner stack';
		priority: 20;
		text: [ ownerStack ]
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> heldMilliseconds [
	"Answer how long, in milliseconds, the acquisition had been held when the receiver was emitted"

	^ heldMilliseconds
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> heldMilliseconds: anInteger [
	heldMilliseconds := anInteger
]

{ #category : #initialization }
GtRrMutexHeldTooLongSignal >> initializeFromTimestamp: aDateAndTime andData: aCollection [
	"Read the fields of the one-line form, see #printOneLineContentsOn:, converting the numbers"

	super initializeFromTimestamp: aDateAndTime andData: aCollection.
	acquisitionCount := self numberFrom: (aCollection at: 4).
	heldMilliseconds := self numberFrom: (aCollection at: 5).
	reportNumber := self numberFrom: (aCollection at: 6).
	ownerName := aCollection at: 7.
	ownerPriority := self numberFrom: (aCollection at: 8).
	waitingCount := self numberFrom: (aCollection at: 9)
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> isWaiting [
	"Answer whether other processes were waiting to acquire the monitor, see #waitingCount"

	^ waitingCount notNil and: [ waitingCount > 0 ]
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> ownerName [
	"Answer the name of the process holding the monitor"

	^ ownerName
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> ownerName: aString [
	ownerName := aString
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> ownerPriority [
	"Answer the priority of the process holding the monitor"

	^ ownerPriority
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> ownerPriority: anInteger [
	ownerPriority := anInteger
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> ownerStack [
	"Answer the call stack of the process holding the monitor, as a String, one frame per line, limited to the watchdog's stackFrameLimit"

	^ ownerStack
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> ownerStack: aString [
	ownerStack := aString
]

{ #category : #printing }
GtRrMutexHeldTooLongSignal >> printOneLineContentsOn: aStream [
	"The owner's stack spans many lines: it is in the JSON log, see #asGtJsonLogDictionary"

	super printOneLineContentsOn: aStream.
	aStream
		<< ' | ';
		<< acquisitionCount asString;
		<< ' | ';
		<< heldMilliseconds asString;
		<< ' | ';
		<< reportNumber asString;
		<< ' | ';
		<< ownerName asString;
		<< ' | ';
		<< ownerPriority asString;
		<< ' | ';
		<< waitingCount asString
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> reportNumber [
	"Answer the number of this report of the acquisition: 1 when it first exceeded the maximum hold, then 2, 3, ... as it crossed further multiples of it"

	^ reportNumber
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> reportNumber: anInteger [
	reportNumber := anInteger
]

{ #category : #printing }
GtRrMutexHeldTooLongSignal >> signalTypeLabel [
	^ 'Mutex Held Too Long Signal'
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> waitingCount [
	"Answer how many processes were waiting to acquire the tracked mutex (advisory, see GtRrTrackedMutex>>#snapshot)"

	^ waitingCount
]

{ #category : #accessing }
GtRrMutexHeldTooLongSignal >> waitingCount: anInteger [
	waitingCount := anInteger
]
