"
I am emitted once by a {{gtClass:GtRrMutexWatchdog}} when a long acquisition of its monitor has ended: one it reported with {{gtClass:GtRrMutexHeldTooLongSignal}}, or one that began and ended between two of its checks, which has a `reportCount` of 0 and an unknown owner.
I carry the acquisitionCount, the total time it was held, the owner's name and the number of reports. The total is exact, from the monitor's long-release record, unless `isApproximate`: the record had been overwritten by a later long release, or the release wasn't recorded, and the total is the longest time the watchdog saw it held, a lower bound.
"
Class {
	#name : #GtRrMutexLongHoldCompletedSignal,
	#superclass : #GtRrMutexWatchdogSignal,
	#instVars : [
		'acquisitionCount',
		'heldMilliseconds',
		'isApproximate',
		'ownerName',
		'reportCount'
	],
	#category : #'RemoteRunner-Signals'
}

{ #category : #'instance creation' }
GtRrMutexLongHoldCompletedSignal class >> fromGtJsonDictionary: aDictionary [
	| signal |
	signal := super fromGtJsonDictionary: aDictionary.
	aDictionary
		at: 'acquisitionCount'
			ifPresent: [ :aValue | signal acquisitionCount: aValue ];
		at: 'heldMilliseconds'
			ifPresent: [ :aValue | signal heldMilliseconds: aValue ];
		at: 'isApproximate' ifPresent: [ :aValue | signal isApproximate: aValue ];
		at: 'ownerName' ifPresent: [ :aValue | signal ownerName: aValue ];
		at: 'reportCount' ifPresent: [ :aValue | signal reportCount: aValue ].
	^ signal
]

{ #category : #accessing }
GtRrMutexLongHoldCompletedSignal >> acquisitionCount [
	"Answer the acquisitionCount of the long hold that ended"

	^ acquisitionCount
]

{ #category : #accessing }
GtRrMutexLongHoldCompletedSignal >> acquisitionCount: anInteger [
	acquisitionCount := anInteger
]

{ #category : #converting }
GtRrMutexLongHoldCompletedSignal >> asGtJsonLogDictionary [
	^ super asGtJsonLogDictionary
		at: 'acquisitionCount' put: acquisitionCount;
		at: 'heldMilliseconds' put: heldMilliseconds;
		at: 'isApproximate' put: isApproximate;
		at: 'ownerName' put: ownerName;
		at: 'reportCount' put: reportCount;
		yourself
]

{ #category : #accessing }
GtRrMutexLongHoldCompletedSignal >> heldMilliseconds [
	"Answer how long, in milliseconds, the acquisition was held in total.
	If #isApproximate, this is the longest time the watchdog saw it held, so it was held at least this long"

	^ heldMilliseconds
]

{ #category : #accessing }
GtRrMutexLongHoldCompletedSignal >> heldMilliseconds: anInteger [
	heldMilliseconds := anInteger
]

{ #category : #initialization }
GtRrMutexLongHoldCompletedSignal >> initializeFromTimestamp: aDateAndTime andData: aCollection [
	"Read the fields of the one-line form, see #printOneLineContentsOn:, converting the numbers and the boolean"

	super initializeFromTimestamp: aDateAndTime andData: aCollection.
	acquisitionCount := self numberFrom: (aCollection at: 4).
	heldMilliseconds := self numberFrom: (aCollection at: 5).
	isApproximate := self booleanFrom: (aCollection at: 6).
	ownerName := aCollection at: 7.
	reportCount := self numberFrom: (aCollection at: 8)
]

{ #category : #accessing }
GtRrMutexLongHoldCompletedSignal >> isApproximate [
	"Answer whether #heldMilliseconds is a lower bound rather than the exact time from the acquisition to its release.
	It is when the monitor's release record had been overwritten by a later release before the watchdog read it"

	^ isApproximate
]

{ #category : #accessing }
GtRrMutexLongHoldCompletedSignal >> isApproximate: aBoolean [
	isApproximate := aBoolean
]

{ #category : #accessing }
GtRrMutexLongHoldCompletedSignal >> ownerName [
	"Answer the name of the process that held the monitor"

	^ ownerName
]

{ #category : #accessing }
GtRrMutexLongHoldCompletedSignal >> ownerName: aString [
	ownerName := aString
]

{ #category : #printing }
GtRrMutexLongHoldCompletedSignal >> printOneLineContentsOn: aStream [
	super printOneLineContentsOn: aStream.
	aStream
		<< ' | ';
		<< acquisitionCount asString;
		<< ' | ';
		<< heldMilliseconds asString;
		<< ' | ';
		<< isApproximate asString;
		<< ' | ';
		<< ownerName asString;
		<< ' | ';
		<< reportCount asString
]

{ #category : #accessing }
GtRrMutexLongHoldCompletedSignal >> reportCount [
	"Answer how many GtRrMutexHeldTooLongSignal were emitted for the acquisition"

	^ reportCount
]

{ #category : #accessing }
GtRrMutexLongHoldCompletedSignal >> reportCount: anInteger [
	reportCount := anInteger
]

{ #category : #printing }
GtRrMutexLongHoldCompletedSignal >> signalTypeLabel [
	^ 'Mutex Long Hold Completed Signal'
]
